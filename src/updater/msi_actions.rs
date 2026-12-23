//! Per-user MSI handoff. The packaged CLI updater already owns its own handoff
//! and calls MSI after stopping the tray. Direct MSI upgrades use these actions.
use super::{process, transaction::ProtectionReservation};
use anyhow::{Context, Result, ensure};
use std::path::PathBuf;
use windows::{
    Win32::{
        Foundation::{CloseHandle, ERROR_INSTALL_FAILURE, ERROR_SUCCESS, HANDLE},
        Security::{GetTokenInformation, TOKEN_ELEVATION, TOKEN_QUERY, TokenElevation},
        System::{
            ApplicationInstallationAndServicing::{
                INSTALLMESSAGE, INSTALLMESSAGE_ERROR, INSTALLMESSAGE_INFO, INSTALLSTATE_DEFAULT,
                MSIHANDLE, MSIRUNMODE_REBOOTATEND, MsiCloseHandle, MsiCreateRecord, MsiGetMode,
                MsiGetPropertyW, MsiGetTargetPathW, MsiProcessMessage, MsiQueryProductStateW,
                MsiRecordSetStringW, MsiSetPropertyW,
            },
            Threading::{GetCurrentProcess, OpenProcessToken},
        },
    },
    core::{HSTRING, PCWSTR, PWSTR, w},
};

const RESTART: PCWSTR = w!("McwRestartPreviousTray");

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

fn require_unelevated_process() -> Result<()> {
    let mut token = HANDLE::default();
    unsafe { OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &mut token) }?;
    let mut elevation = TOKEN_ELEVATION::default();
    let mut length = 0;
    let result = unsafe {
        let result = GetTokenInformation(
            token,
            TokenElevation,
            Some((&mut elevation as *mut TOKEN_ELEVATION).cast()),
            size_of::<TOKEN_ELEVATION>() as u32,
            &mut length,
        );
        let _ = CloseHandle(token);
        result
    };
    result?;
    ensure!(
        elevation.TokenIsElevated == 0,
        "open the per-user MSI normally from your desktop to restart MicCamWatch safely"
    );
    Ok(())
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
    require_unelevated_process()?;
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
    require_unelevated_process()?;
    let folder = installation_folder(install)?;
    let companion = folder.join("mcw-tray.exe");
    if let Some(tray) = process::installed_running_tray(&folder.join("mcw.exe"), &companion)? {
        tray.require_installer_user()?;
    } else {
        process::restart_installed_tray_for_msi(&companion)?;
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
