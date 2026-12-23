//! Per-user MSI handoff. The packaged CLI updater already owns its own handoff
//! and calls MSI after stopping the tray. Direct MSI upgrades use these actions.
use super::{process, transaction::ProtectionReservation};
use anyhow::{Context, Result, ensure};
use std::path::{Path, PathBuf};
use windows::{
    Win32::{
        Foundation::{
            CloseHandle, ERROR_INSTALL_FAILURE, ERROR_SUCCESS, HANDLE, HWND, RPC_E_CHANGED_MODE,
        },
        Security::{
            GetTokenInformation, TOKEN_ELEVATION, TOKEN_ELEVATION_TYPE, TOKEN_QUERY,
            TokenElevation, TokenElevationType, TokenElevationTypeFull,
        },
        System::{
            ApplicationInstallationAndServicing::{
                INSTALLMESSAGE, INSTALLMESSAGE_ERROR, INSTALLMESSAGE_INFO, INSTALLSTATE_DEFAULT,
                MSIHANDLE, MSIRUNMODE_REBOOTATEND, MsiCloseHandle, MsiCreateRecord, MsiGetMode,
                MsiGetPropertyW, MsiGetTargetPathW, MsiProcessMessage, MsiQueryProductStateW,
                MsiRecordSetStringW, MsiSetPropertyW,
            },
            Com::{
                CLSCTX_LOCAL_SERVER, COINIT_APARTMENTTHREADED, CoCreateInstance, CoInitializeEx,
                CoUninitialize, IServiceProvider,
            },
            Threading::{
                GetCurrentProcess, OpenProcess, OpenProcessToken, PROCESS_QUERY_LIMITED_INFORMATION,
            },
            Variant::VARIANT,
        },
        UI::{
            Shell::{
                IShellBrowser, IShellDispatch2, IShellFolderViewDual, IShellWindows,
                SID_STopLevelBrowser, SVGIO_BACKGROUND, SWC_DESKTOP, SWFO_NEEDDISPATCH,
                ShellWindows,
            },
            WindowsAndMessaging::{GetShellWindow, GetWindowThreadProcessId},
        },
    },
    core::{BSTR, HSTRING, Interface, PCWSTR, PWSTR, w},
};

const RESTART: PCWSTR = w!("McwRestartPreviousTray");
const REQUIRE_NON_ELEVATED: PCWSTR = w!("McwRestartRequireNonElevated");

fn msi_result(code: u32) -> Result<()> {
    ensure!(code == ERROR_SUCCESS.0, "Windows Installer error {code}");
    Ok(())
}

fn property(install: MSIHANDLE, name: PCWSTR) -> Result<String> {
    let mut buffer = [0u16; 512];
    let mut length = buffer.len() as u32;
    msi_result(unsafe {
        MsiGetPropertyW(
            install,
            name,
            Some(PWSTR(buffer.as_mut_ptr())),
            Some(&mut length),
        )
    })?;
    Ok(String::from_utf16(&buffer[..length as usize])?)
}

fn installation_folder(install: MSIHANDLE) -> Result<PathBuf> {
    use std::{ffi::OsString, os::windows::ffi::OsStringExt};

    let mut buffer = vec![0u16; 32768];
    let mut length = buffer.len() as u32;
    msi_result(unsafe {
        MsiGetTargetPathW(
            install,
            w!("INSTALLFOLDER"),
            Some(PWSTR(buffer.as_mut_ptr())),
            Some(&mut length),
        )
    })?;
    let chosen = PathBuf::from(OsString::from_wide(&buffer[..length as usize]));
    super::portable::require_real_profile()?;
    let expected = super::portable::local_app_data()?
        .join("Programs")
        .join("MicCamWatch");
    crate::uninstall::windows::safe_ancestors(&expected)?;
    ensure!(
        chosen.canonicalize()? == expected.canonicalize()?,
        "the installation is outside this user's MicCamWatch directory"
    );
    Ok(expected)
}

pub(super) fn process_elevation(process: HANDLE) -> Result<(bool, bool)> {
    let mut token = HANDLE::default();
    unsafe { OpenProcessToken(process, TOKEN_QUERY, &mut token) }?;
    let mut elevation = TOKEN_ELEVATION::default();
    let mut elevation_type = TOKEN_ELEVATION_TYPE::default();
    let mut length = 0;
    let result = unsafe {
        let first = GetTokenInformation(
            token,
            TokenElevation,
            Some((&mut elevation as *mut TOKEN_ELEVATION).cast()),
            size_of::<TOKEN_ELEVATION>() as u32,
            &mut length,
        );
        let second = GetTokenInformation(
            token,
            TokenElevationType,
            Some((&mut elevation_type as *mut TOKEN_ELEVATION_TYPE).cast()),
            size_of::<TOKEN_ELEVATION_TYPE>() as u32,
            &mut length,
        );
        let _ = CloseHandle(token);
        first.and(second)
    };
    result?;
    Ok((
        elevation.TokenIsElevated != 0,
        elevation_type == TokenElevationTypeFull,
    ))
}

pub(super) fn verify_target_elevation(
    elevated: bool,
    uac_full: bool,
    require_non_elevated: bool,
) -> Result<()> {
    ensure!(
        !uac_full,
        "the process is running with UAC-elevated privileges"
    );
    ensure!(
        !require_non_elevated || !elevated,
        "the process is running with elevated privileges"
    );
    Ok(())
}

fn requires_non_elevated_restart(
    tray_elevated: bool,
    tray_uac_full: bool,
    installer_uac_full: bool,
) -> bool {
    !tray_elevated || tray_uac_full || installer_uac_full
}

struct Apartment(bool);
impl Drop for Apartment {
    fn drop(&mut self) {
        if self.0 {
            unsafe { CoUninitialize() };
        }
    }
}

struct DesktopLauncher {
    shell: IShellDispatch2,
    _apartment: Apartment,
}

impl DesktopLauncher {
    fn for_elevated_installer(require_non_elevated: bool) -> Result<Option<Self>> {
        let (elevated, uac_full) = process_elevation(unsafe { GetCurrentProcess() })?;
        if !elevated {
            return Ok(None);
        }
        let require_non_elevated = require_non_elevated || uac_full;
        // The Installer's custom-action server can have an elevated primary
        // token even when installing a per-user package. Delegate to the actual
        // desktop shell. Do not copy tokens or start the tray as the server.
        let initialized = unsafe { CoInitializeEx(None, COINIT_APARTMENTTHREADED) };
        if initialized != RPC_E_CHANGED_MODE {
            initialized.ok()?;
        }
        let apartment = Apartment(initialized.is_ok());
        let windows: IShellWindows =
            unsafe { CoCreateInstance(&ShellWindows, None, CLSCTX_LOCAL_SERVER) }
                .context("could not connect to the Windows desktop shell")?;
        let mut desktop = 0;
        let dispatch = unsafe {
            windows.FindWindowSW(
                &VARIANT::from(0),
                &VARIANT::default(),
                SWC_DESKTOP,
                &mut desktop,
                SWFO_NEEDDISPATCH,
            )
        }?;
        let shell_window = unsafe { GetShellWindow() };
        ensure!(
            desktop != 0 && !shell_window.0.is_null(),
            "no interactive Windows desktop shell"
        );
        let (mut owner, mut shell_owner) = (0, 0);
        unsafe {
            GetWindowThreadProcessId(HWND(desktop as u32 as usize as *mut _), Some(&mut owner));
            GetWindowThreadProcessId(shell_window, Some(&mut shell_owner));
        }
        ensure!(
            owner != 0 && owner == shell_owner,
            "desktop shell identity unavailable"
        );
        let process = unsafe { OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, owner) }?;
        let authorized = (|| -> Result<()> {
            crate::windows_control::require_same_interactive_user(process.0, owner)?;
            let (shell_elevated, shell_uac_full) = process_elevation(process)?;
            verify_target_elevation(shell_elevated, shell_uac_full, require_non_elevated)
                .context("the Windows desktop shell does not meet the privilege check")?;
            Ok(())
        })();
        let _ = unsafe { CloseHandle(process) };
        authorized?;
        let services: IServiceProvider = dispatch.cast()?;
        let browser: IShellBrowser = unsafe { services.QueryService(&SID_STopLevelBrowser) }?;
        let view = unsafe { browser.QueryActiveShellView() }?;
        let folder: IShellFolderViewDual = unsafe { view.GetItemObject(SVGIO_BACKGROUND) }?;
        let shell = unsafe { folder.Application() }?.cast()?;
        Ok(Some(Self {
            shell,
            _apartment: apartment,
        }))
    }

    fn start_tray(&self, image: &Path) -> Result<()> {
        use std::os::windows::ffi::OsStrExt;
        let path = BSTR::from_wide(&image.as_os_str().encode_wide().collect::<Vec<_>>());
        let empty = VARIANT::default();
        unsafe {
            self.shell
                .ShellExecute(&path, &empty, &empty, &VARIANT::from("open"), &empty)
        }?;
        Ok(())
    }
}

fn stop_tray(install: MSIHANDLE) -> Result<()> {
    let folder = installation_folder(install)?;
    let Some(tray) =
        process::installed_running_tray(&folder.join("mcw.exe"), &folder.join("mcw-tray.exe"))?
    else {
        // A protection owner can survive a tray exit. Read intent even when the
        // tray was stopped. The CLI updater can already hold the same locks.
        crate::platform::ensure_microphone_update_inactive()?;
        crate::privacy::ensure_camera_update_inactive()?;
        return Ok(());
    };
    tray.require_installer_user()?;
    let (tray_elevated, tray_uac_full) = tray.is_elevated()?;
    let (_, installer_uac_full) = process_elevation(unsafe { GetCurrentProcess() })?;
    let require_non_elevated =
        requires_non_elevated_restart(tray_elevated, tray_uac_full, installer_uac_full);
    let _launcher = DesktopLauncher::for_elevated_installer(require_non_elevated)
        .context("an ordinary-user tray restart could not be arranged")?;
    let _protection = ProtectionReservation::acquire().context(
        "an active or pending MicCamWatch protection prevents a safe MSI upgrade; the tray was left running",
    )?;
    // Store recovery intent before asking the tray to stop. If it refuses the
    // request, recovery detects the original running process and leaves it alone.
    let old = property(install, w!("WIX_UPGRADE_DETECTED"))?;
    ensure!(
        !old.is_empty() && !old.contains(';'),
        "cannot identify one previous installation"
    );
    msi_result(unsafe {
        MsiSetPropertyW(
            install,
            REQUIRE_NON_ELEVATED,
            if require_non_elevated {
                w!("1")
            } else {
                w!("0")
            },
        )
    })?;
    msi_result(unsafe { MsiSetPropertyW(install, RESTART, &HSTRING::from(old)) })?;
    report(
        install,
        INSTALLMESSAGE_INFO,
        "MicCamWatch was running. Requesting cooperative shutdown.",
    );
    tray.stop()
}

fn restart_tray(install: MSIHANDLE, committed: bool) -> Result<()> {
    let old = property(install, RESTART)?;
    if old.is_empty() {
        return Ok(());
    }
    let product = if committed {
        property(install, w!("ProductCode"))?
    } else {
        old
    };
    ensure!(
        unsafe { MsiQueryProductStateW(&HSTRING::from(product)) } == INSTALLSTATE_DEFAULT,
        "Windows Installer has not confirmed the expected installed or restored product"
    );
    ensure!(
        !unsafe { MsiGetMode(install, MSIRUNMODE_REBOOTATEND) }.as_bool(),
        "an operating system restart is required to complete the installation"
    );
    let folder = installation_folder(install)?;
    let companion = folder.join("mcw-tray.exe");
    let require_non_elevated = property(install, REQUIRE_NON_ELEVATED)
        .map(|value| value != "0")
        .unwrap_or(true);
    if let Some(tray) = process::installed_running_tray(&folder.join("mcw.exe"), &companion)? {
        tray.verify_msi_restart(require_non_elevated)?;
    } else {
        if let Some(launcher) = DesktopLauncher::for_elevated_installer(require_non_elevated)? {
            launcher.start_tray(&companion)?;
        } else {
            process::restart_installed_tray_for_msi(&companion)?;
        }
        process::wait_for_installed_tray(&companion, require_non_elevated)?;
    }
    report(
        install,
        INSTALLMESSAGE_INFO,
        "MicCamWatch resident tray is running in the installation user's session.",
    );
    Ok(())
}

fn report(install: MSIHANDLE, kind: INSTALLMESSAGE, message: &str) {
    let record = unsafe { MsiCreateRecord(1) };
    if record != MSIHANDLE(0) {
        unsafe {
            let _ = MsiRecordSetStringW(record, 0, w!("[1]"));
            let _ = MsiRecordSetStringW(record, 1, &HSTRING::from(message));
            let _ = MsiProcessMessage(install, kind, record);
            let _ = MsiCloseHandle(record);
        }
    }
}

fn action(install: MSIHANDLE, explanation: &str, run: impl FnOnce() -> Result<()>) -> u32 {
    let error = match std::panic::catch_unwind(std::panic::AssertUnwindSafe(run)) {
        Ok(Ok(())) => return ERROR_SUCCESS.0,
        Ok(Err(error)) => format!("{error:#}"),
        Err(_) => "unexpected MicCamWatch installer action failure".to_owned(),
    };
    report(
        install,
        INSTALLMESSAGE_ERROR,
        &format!("{explanation}\n\n{error}"),
    );
    ERROR_INSTALL_FAILURE.0
}

#[unsafe(no_mangle)]
extern "system" fn McwStopTray(install: MSIHANDLE) -> u32 {
    action(
        install,
        "MicCamWatch could not prepare the upgrade.",
        || stop_tray(install),
    )
}

#[unsafe(no_mangle)]
extern "system" fn McwStartTray(install: MSIHANDLE) -> u32 {
    action(
        install,
        "The installation completed, but MicCamWatch could not restart. Open MicCamWatch from the Start menu.",
        || restart_tray(install, true),
    )
}

#[unsafe(no_mangle)]
extern "system" fn McwRecoverTray(install: MSIHANDLE) -> u32 {
    action(
        install,
        "MicCamWatch could not confirm recovery of the previous running installation. Check the installed version and reopen MicCamWatch.",
        || restart_tray(install, false),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn elevation_policy_blocks_uac_escalation_and_preserves_session_level() {
        // Standard user or UAC-limited tray always requires non-elevated restart.
        assert!(requires_non_elevated_restart(false, false, false));
        assert!(requires_non_elevated_restart(false, false, true));
        // Even a manually UAC-elevated tray drops back to the normal desktop shell.
        assert!(requires_non_elevated_restart(true, true, true));
        // Only a non-split session (no UAC / built-in admin) matches default elevation.
        assert!(!requires_non_elevated_restart(true, false, false));

        // UAC split-token Full elevation is always rejected for shell or restarted tray.
        assert!(verify_target_elevation(true, true, false).is_err());
        assert!(verify_target_elevation(true, true, true).is_err());
        // Escalating a non-elevated tray is always rejected.
        assert!(verify_target_elevation(true, false, true).is_err());
        // Non-elevated target always passes; non-split default passes only when not restricted.
        assert!(verify_target_elevation(false, false, true).is_ok());
        assert!(verify_target_elevation(false, false, false).is_ok());
        assert!(verify_target_elevation(true, false, false).is_ok());
    }
}
