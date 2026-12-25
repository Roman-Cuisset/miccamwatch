#[cfg(windows)]
pub(crate) mod capture;
mod content;
#[cfg(unix)]
mod unix;
#[cfg(unix)]
pub use unix::{ensure_identity, notify_access, notify_message};

#[cfg(windows)]
use crate::{
    i18n::Language,
    model::{Access, Action},
};
#[cfg(windows)]
use winreg::{RegKey, enums::HKEY_CURRENT_USER};

#[cfg(windows)]
use windows::{
    Data::Xml::Dom::XmlDocument,
    UI::Notifications::{NotificationSetting, ToastNotification, ToastNotificationManager},
    core::HSTRING,
};
#[cfg(windows)]
pub(crate) const APP_ID: &HSTRING = windows::core::h!("MicCamWatch.MicCamWatch");

#[cfg(windows)]
#[derive(Clone, Copy)]
pub(crate) enum NotificationIdentity {
    Installed,
    #[cfg(any(test, feature = "flutter-desktop"))]
    Qualification,
}

#[cfg(windows)]
fn identity_id(identity: NotificationIdentity) -> &'static HSTRING {
    match identity {
        NotificationIdentity::Installed => APP_ID,
        #[cfg(any(test, feature = "flutter-desktop"))]
        NotificationIdentity::Qualification => windows::core::h!("MicCamWatch.Qualification"),
    }
}

#[cfg(windows)]
fn resolve_logo_path() -> Option<std::path::PathBuf> {
    if let Ok(exe) = std::env::current_exe() {
        let exe = crate::autostart::normalize_windows_path(&exe);
        if let Some(dir) = exe.parent() {
            for candidate in [
                dir.join(r"desktop\data\flutter_assets\assets\miccamwatch.png"),
                dir.join("miccamwatch.png"),
                dir.join(r"..\..\desktop\flutter\assets\miccamwatch.png"),
            ] {
                if candidate.is_file() {
                    return Some(crate::autostart::normalize_windows_path(&candidate));
                }
            }
        }
    }
    None
}

#[cfg(windows)]
fn path_to_file_uri(path: &std::path::Path) -> String {
    let normalized = crate::autostart::normalize_windows_path(path);
    let forward = normalized.to_string_lossy().replace('\\', "/");
    let escaped = forward.replace(' ', "%20");
    if escaped.starts_with('/') {
        format!("file://{escaped}")
    } else {
        format!("file:///{escaped}")
    }
}

#[cfg(windows)]
fn ensure_identity_for(identity: NotificationIdentity) -> anyhow::Result<()> {
    let root = RegKey::predef(HKEY_CURRENT_USER);
    let (key, _) = root.create_subkey(format!(
        r"Software\Classes\AppUserModelId\{}",
        identity_id(identity)
    ))?;
    key.set_value(
        "DisplayName",
        &match identity {
            NotificationIdentity::Installed => "MicCamWatch",
            #[cfg(any(test, feature = "flutter-desktop"))]
            NotificationIdentity::Qualification => "MicCamWatch TEST Qualification",
        },
    )?;
    key.set_value("ShowInSettings", &1u32)?;
    if let Some(logo) = resolve_logo_path() {
        key.set_value("IconUri", &logo.to_string_lossy().to_string())?;
        key.set_value("IconBackgroundColor", &"00000000")?;
    }
    Ok(())
}

#[cfg(windows)]
pub fn ensure_identity() -> anyhow::Result<()> {
    ensure_identity_for(NotificationIdentity::Installed)
}

#[cfg(windows)]
pub fn content_for_test(
    access: &Access,
    action: Action,
    lang: Language,
    detailed: bool,
) -> (String, String) {
    content::access_content_with_mode(access, action, lang, detailed)
}

#[cfg(windows)]
/// Sends a toast directly through WinRT. The watcher handles deduplication.
pub fn notify_access(access: &Access, action: Action, lang: Language) -> windows::core::Result<()> {
    let detailed = crate::settings::Settings::load()
        .map(|s| s.detailed_notifications)
        .unwrap_or(false);
    let (title, detail) = content::access_content_with_mode(access, action, lang, detailed);

    show_toast(&title, &detail)
}

#[cfg(windows)]
pub fn notify_message(title: &str, detail: &str) -> windows::core::Result<()> {
    show_toast(title, detail)
}

#[cfg(windows)]
fn show_toast(title: &str, detail: &str) -> windows::core::Result<()> {
    deliver_message(title, detail, NotificationIdentity::Installed).map(|_| ())
}

#[cfg(windows)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum DeliveryOutcome {
    SuppressedDisabled,
    SuppressedPaused,
    Submitted,
}

#[cfg(windows)]
pub(crate) fn deliver_message(
    title: &str,
    detail: &str,
    identity: NotificationIdentity,
) -> windows::core::Result<DeliveryOutcome> {
    let settings = crate::settings::Settings::load().map_err(|error| {
        windows::core::Error::new(
            windows::core::HRESULT(0x80004005u32 as i32),
            format!("failed to read notification preferences: {error:#}"),
        )
    })?;
    if let Some(suppressed) = preference_gate(&settings) {
        return Ok(suppressed);
    }
    let xml = toast_document(title, detail, settings.sound_enabled)?;
    let toast = ToastNotification::CreateToastNotification(&xml)?;
    ensure_identity_for(identity).map_err(|error| {
        windows::core::Error::new(
            windows::core::HRESULT(0x80004005u32 as i32),
            format!("failed to register notification identity: {error:#}"),
        )
    })?;
    let notifier = ToastNotificationManager::CreateToastNotifierWithId(identity_id(identity))?;
    let catalog_missing = match notifier.Setting() {
        Ok(NotificationSetting::Enabled) => false,
        Ok(setting) => return Err(unavailable_notification_setting(setting)),
        // An unpackaged AUMID's notification catalog entry is created by its
        // first official Show, not by CreateToastNotifier/registry metadata.
        // Show still enforces Windows policy; no OS preference is changed here.
        Err(error) if error.code() == windows::core::HRESULT(0x80070490u32 as i32) => true,
        Err(error) => return Err(error),
    };
    notifier.Show(&toast)?;
    if catalog_missing {
        // Never turn absent/unknown permission into an enabled claim.
        let setting = notifier.Setting()?;
        if setting != NotificationSetting::Enabled {
            return Err(unavailable_notification_setting(setting));
        }
    }
    Ok(DeliveryOutcome::Submitted)
}

#[cfg(windows)]
fn unavailable_notification_setting(setting: NotificationSetting) -> windows::core::Error {
    windows::core::Error::new(
        windows::core::HRESULT(0x80070005u32 as i32),
        format!(
            "Windows notifications unavailable for this application (setting {})",
            setting.0
        ),
    )
}

#[cfg(windows)]
fn preference_gate(settings: &crate::settings::Settings) -> Option<DeliveryOutcome> {
    preference_gate_at(settings, chrono::Utc::now())
}

#[cfg(windows)]
fn preference_gate_at(
    settings: &crate::settings::Settings,
    now: chrono::DateTime<chrono::Utc>,
) -> Option<DeliveryOutcome> {
    if !settings.notifications_enabled {
        Some(DeliveryOutcome::SuppressedDisabled)
    } else if settings
        .pause_notifications_until
        .is_some_and(|until| until > now)
    {
        Some(DeliveryOutcome::SuppressedPaused)
    } else {
        None
    }
}

#[cfg(windows)]
fn escape_xml(value: &str) -> String {
    let mut out = String::with_capacity(value.len());
    for ch in value.chars() {
        match ch {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            '\'' => out.push_str("&apos;"),
            other => out.push(other),
        }
    }
    out
}

#[cfg(windows)]
fn toast_document(title: &str, detail: &str, sound: bool) -> windows::core::Result<XmlDocument> {
    let logo_xml = resolve_logo_path()
        .map(|path| {
            let uri = escape_xml(&path_to_file_uri(&path));
            format!(r#"<image placement="appLogoOverride" hint-crop="none" src="{uri}"/>"#)
        })
        .unwrap_or_default();
    let silent = if sound { "false" } else { "true" };
    let payload = format!(
        r#"<toast><visual><binding template="ToastGeneric">{logo_xml}<text>{}</text><text>{}</text></binding></visual><audio silent="{silent}"/></toast>"#,
        escape_xml(title),
        escape_xml(detail),
    );
    let xml = XmlDocument::new()?;
    xml.LoadXml(&HSTRING::from(payload))?;
    Ok(xml)
}

#[cfg(all(test, windows))]
mod tests {
    use super::*;
    use windows::Win32::System::Com::{COINIT_MULTITHREADED, CoInitializeEx, CoUninitialize};

    #[test]
    fn live_master_and_pause_gates_are_conservative_at_exact_expiry() {
        let now = chrono::DateTime::parse_from_rfc3339("2026-10-29T12:00:00Z")
            .unwrap()
            .with_timezone(&chrono::Utc);
        let mut settings = crate::settings::Settings {
            notifications_enabled: false,
            sound_enabled: true,
            pause_notifications_until: Some(now + chrono::Duration::seconds(1)),
            ..Default::default()
        };
        assert_eq!(
            preference_gate_at(&settings, now),
            Some(DeliveryOutcome::SuppressedDisabled)
        );
        settings.notifications_enabled = true;
        assert_eq!(
            preference_gate_at(&settings, now),
            Some(DeliveryOutcome::SuppressedPaused)
        );
        assert_eq!(
            preference_gate_at(&settings, now + chrono::Duration::seconds(1)),
            None
        );
        settings.pause_notifications_until = None;
        assert_eq!(preference_gate_at(&settings, now), None);
        settings.notifications_enabled = false;
        assert_eq!(
            preference_gate_at(&settings, now),
            Some(DeliveryOutcome::SuppressedDisabled)
        );
    }

    #[test]
    fn qualification_identity_is_not_the_installed_identity() {
        assert_ne!(identity_id(NotificationIdentity::Qualification), APP_ID);
    }

    #[test]
    fn native_toast_audio_obeys_the_sound_preference_without_delivery() -> anyhow::Result<()> {
        unsafe { CoInitializeEx(None, COINIT_MULTITHREADED).ok()? };
        let result = (|| -> anyhow::Result<()> {
            for sound in [false, true] {
                let document = toast_document("MCW", "Preference qualification", sound)?;
                let toast = ToastNotification::CreateToastNotification(&document)?;
                let audio = toast
                    .Content()?
                    .GetElementsByTagName(&HSTRING::from("audio"))?;
                assert_eq!(audio.Length()?, 1);
                let silent = audio
                    .Item(0)?
                    .Attributes()?
                    .GetNamedItem(&HSTRING::from("silent"))?;
                assert_eq!(
                    silent.InnerText()?.to_string(),
                    if sound { "false" } else { "true" }
                );
            }
            Ok(())
        })();
        unsafe { CoUninitialize() };
        result
    }
}
