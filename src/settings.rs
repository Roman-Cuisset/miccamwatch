use anyhow::{Context, Result};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
#[cfg(windows)]
use std::os::windows::ffi::OsStrExt;
use std::{
    env, fs,
    io::Write,
    path::PathBuf,
    sync::atomic::{AtomicU64, Ordering},
};
#[cfg(unix)]
use std::{ffi::OsStr, path::Path};
#[cfg(windows)]
use windows::{
    Win32::Storage::FileSystem::{MOVEFILE_REPLACE_EXISTING, MOVEFILE_WRITE_THROUGH, MoveFileExW},
    core::PCWSTR,
};

#[derive(Clone, Copy, Debug, Default, Deserialize, Eq, PartialEq, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum PrivacyProfile {
    Private,
    Meeting,
    Development,
    #[default]
    Balanced,
}

impl PrivacyProfile {
    pub fn assessment_profile(self) -> crate::config::Profile {
        match self {
            Self::Private => crate::config::Profile::Strict,
            Self::Development => crate::config::Profile::Conservative,
            Self::Meeting | Self::Balanced => crate::config::Profile::Balanced,
        }
    }
}

#[derive(Clone, Copy, Debug, Default, Deserialize, Eq, PartialEq, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum DesktopTheme {
    #[default]
    System,
    Light,
    Dark,
}

impl DesktopTheme {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::System => "system",
            Self::Light => "light",
            Self::Dark => "dark",
        }
    }
}

#[derive(Clone, Copy, Debug, Default, Deserialize, Eq, PartialEq, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum DesktopPage {
    #[default]
    Overview,
    Controls,
    History,
    Settings,
    Diagnostics,
    About,
}

#[derive(Clone, Copy, Debug, Default, Deserialize, Eq, PartialEq, Serialize)]
#[serde(deny_unknown_fields)]
pub struct DesktopAppearance {
    pub theme: DesktopTheme,
    pub advanced: bool,
    pub last_page: DesktopPage,
    pub onboarding_seen: bool,
}

#[derive(Clone, Debug, Default, Deserialize, Eq, PartialEq, Serialize)]
#[serde(default, deny_unknown_fields)]
pub struct DesktopSettings {
    pub appearance: DesktopAppearance,
    pub automatic_updates: bool,
    pub monochrome_icons: bool,
    pub last_automatic_check: Option<DateTime<Utc>>,
    pub last_update_notification: Option<String>,
}

fn is_false(value: &bool) -> bool {
    !*value
}

fn is_true(value: &bool) -> bool {
    *value
}

#[derive(Clone, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(default, deny_unknown_fields)]
pub struct Settings {
    pub notifications_enabled: bool,
    // Omit new M3/M4 fields when at default values so older releases with
    // deny_unknown_fields (e.g. 0.18.1/0.23.0 rollback & upgrade tests) keep
    // reading settings.toml cleanly.
    #[serde(skip_serializing_if = "is_false")]
    pub detailed_notifications: bool,
    pub sound_enabled: bool,
    #[serde(skip_serializing_if = "is_true")]
    pub sound_mic_start: bool,
    #[serde(skip_serializing_if = "is_true")]
    pub sound_cam_start: bool,
    #[serde(skip_serializing_if = "is_false")]
    pub sound_stop: bool,
    #[serde(skip_serializing_if = "is_true")]
    pub sound_protection: bool,
    #[serde(skip_serializing_if = "is_false")]
    pub network_correlation_enabled: bool,
    pub show_ready: bool,
    pub history_enabled: bool,
    pub profile: PrivacyProfile,
    pub pause_notifications_until: Option<DateTime<Utc>>,
    pub mute_on_lock: bool,
    pub block_camera_on_lock: bool,
    pub restore_on_unlock: bool,
    #[serde(skip)]
    pub desktop: DesktopSettings,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            notifications_enabled: true,
            detailed_notifications: false,
            sound_enabled: false,
            sound_mic_start: true,
            sound_cam_start: true,
            sound_stop: false,
            sound_protection: true,
            network_correlation_enabled: false,
            show_ready: false,
            history_enabled: true,
            profile: PrivacyProfile::Balanced,
            pause_notifications_until: None,
            mute_on_lock: false,
            block_camera_on_lock: false,
            restore_on_unlock: true,
            desktop: DesktopSettings::default(),
        }
    }
}

impl Settings {
    pub fn load() -> Result<Self> {
        read_toml(&settings_path()?)
    }

    pub fn load_desktop() -> Result<DesktopSettings> {
        read_toml(&desktop_path(&settings_path()?))
    }

    pub fn load_all() -> Result<Self> {
        let path = settings_path()?;
        let mut settings: Self = read_toml(&path)?;
        settings.desktop = read_toml(&desktop_path(&path))?;
        Ok(settings)
    }

    /// Merge one change with the latest preferences under a stable process lock.
    pub fn update(change: impl FnOnce(&mut Self)) -> Result<Self> {
        update_at(&settings_path()?, change)
    }

    /// Validate against the latest values while holding the existing stable
    /// settings lock. A rejected change never replaces the persisted file.
    pub fn update_checked(change: impl FnOnce(&mut Self) -> Result<()>) -> Result<Self> {
        update_checked_at(&settings_path()?, change)
    }

    pub fn update_desktop_checked(
        change: impl FnOnce(&mut DesktopSettings) -> Result<()>,
    ) -> Result<DesktopSettings> {
        let path = settings_path()?;
        update_saved(&path, &desktop_path(&path), change)
    }

    pub fn notifications_paused(&self) -> bool {
        self.pause_notifications_until
            .is_some_and(|until| until > Utc::now())
    }
}

#[cfg(test)]
fn load_at(path: &std::path::Path) -> Result<Settings> {
    read_toml(path)
}

fn desktop_path(path: &std::path::Path) -> PathBuf {
    // Keep a stable-format settings.toml readable by v0.22.2 after MSI recovery.
    path.with_file_name("desktop-settings.toml")
}

fn read_toml<T: serde::de::DeserializeOwned + Default>(path: &std::path::Path) -> Result<T> {
    match fs::read_to_string(path) {
        Ok(contents) => toml::from_str(&contents)
            .with_context(|| format!("invalid settings {}", path.display())),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(T::default()),
        Err(error) => {
            Err(error).with_context(|| format!("failed to read settings {}", path.display()))
        }
    }
}

fn update_at(path: &std::path::Path, change: impl FnOnce(&mut Settings)) -> Result<Settings> {
    update_checked_at(path, |settings| {
        change(settings);
        Ok(())
    })
}

fn update_checked_at(
    path: &std::path::Path,
    change: impl FnOnce(&mut Settings) -> Result<()>,
) -> Result<Settings> {
    update_saved(path, path, change)
}

fn update_saved<T: serde::de::DeserializeOwned + Default + Serialize>(
    lock_path: &std::path::Path,
    path: &std::path::Path,
    change: impl FnOnce(&mut T) -> Result<()>,
) -> Result<T> {
    fs::create_dir_all(lock_path.parent().context("settings path has no parent")?)?;
    let mut options = fs::OpenOptions::new();
    options.read(true).write(true).create(true).truncate(false);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options
            .mode(0o600)
            .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC);
    }
    // Never remove or atomically replace this file: all writers must lock the
    // same inode, even while the adjacent settings file is replaced.
    let lock = options
        .open(lock_path.with_extension("lock"))
        .context("cannot open settings lock")?;
    lock.lock().context("cannot lock settings")?;
    let mut settings = read_toml(path)?;
    change(&mut settings)?;
    save_at(&settings, path)?;
    Ok(settings)
}

fn save_at(settings: &impl Serialize, path: &std::path::Path) -> Result<()> {
    let parent = path.parent().context("settings path has no parent")?;
    fs::create_dir_all(parent)?;
    static NEXT_TEMP: AtomicU64 = AtomicU64::new(0);
    let (temporary, mut file) = loop {
        let nonce = NEXT_TEMP.fetch_add(1, Ordering::Relaxed);
        let candidate = path.with_extension(format!("toml.tmp.{}.{}", std::process::id(), nonce));
        match fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&candidate)
        {
            Ok(file) => break (candidate, file),
            Err(error) if error.kind() == std::io::ErrorKind::AlreadyExists => continue,
            Err(error) => return Err(error).context("failed to stage settings"),
        }
    };
    let result: Result<()> = (|| {
        file.write_all(toml::to_string_pretty(settings)?.as_bytes())?;
        file.sync_all()?;
        drop(file);
        #[cfg(windows)]
        {
            let from: Vec<u16> = temporary.as_os_str().encode_wide().chain(Some(0)).collect();
            let to: Vec<u16> = path.as_os_str().encode_wide().chain(Some(0)).collect();
            unsafe {
                MoveFileExW(
                    PCWSTR(from.as_ptr()),
                    PCWSTR(to.as_ptr()),
                    MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH,
                )
            }?;
        }
        #[cfg(unix)]
        fs::rename(&temporary, path)?;
        Ok(())
    })();
    if result.is_err() {
        let _ = fs::remove_file(&temporary);
    }
    result.with_context(|| format!("failed to replace settings {}", path.display()))
}

#[cfg(windows)]
pub fn config_dir() -> Result<PathBuf> {
    env::var_os("APPDATA")
        .map(PathBuf::from)
        .map(|path| path.join("MicCamWatch"))
        .context("APPDATA is unavailable")
}

#[cfg(windows)]
pub fn data_dir() -> Result<PathBuf> {
    env::var_os("LOCALAPPDATA")
        .map(PathBuf::from)
        .map(|path| path.join("MicCamWatch"))
        .context("LOCALAPPDATA is unavailable")
}

#[cfg(unix)]
fn unix_app_dir(xdg: Option<&OsStr>, home: Option<&OsStr>, fallback: &str) -> Result<PathBuf> {
    let base = xdg
        .map(Path::new)
        .filter(|path| path.is_absolute())
        .map(Path::to_path_buf)
        .or_else(|| {
            home.map(Path::new)
                .filter(|path| path.is_absolute())
                .map(|path| path.join(fallback))
        })
        .context("neither an absolute XDG directory nor an absolute HOME is available")?;
    Ok(base.join("MicCamWatch"))
}

#[cfg(unix)]
pub fn config_dir() -> Result<PathBuf> {
    unix_app_dir(
        env::var_os("XDG_CONFIG_HOME").as_deref(),
        env::var_os("HOME").as_deref(),
        ".config",
    )
}

#[cfg(unix)]
pub fn data_dir() -> Result<PathBuf> {
    unix_app_dir(
        env::var_os("XDG_DATA_HOME").as_deref(),
        env::var_os("HOME").as_deref(),
        ".local/share",
    )
}

pub fn settings_path() -> Result<PathBuf> {
    Ok(config_dir()?.join("settings.toml"))
}

pub fn default_policy_path() -> Result<PathBuf> {
    Ok(config_dir()?.join("policy.toml"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn subsequent_save_replaces_settings_without_losing_existing_file() {
        let path = std::env::temp_dir().join(format!(
            "mcw-settings-{}-{}.toml",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let mut settings = Settings {
            notifications_enabled: false,
            ..Settings::default()
        };
        save_at(&settings, &path).unwrap();
        settings.notifications_enabled = true;
        settings.block_camera_on_lock = true;
        save_at(&settings, &path).unwrap();
        let saved: Settings = toml::from_str(&fs::read_to_string(&path).unwrap()).unwrap();
        assert!(saved.notifications_enabled);
        assert!(saved.block_camera_on_lock);
        fs::remove_file(path).unwrap();
    }
    #[test]
    fn concurrent_changes_merge_with_the_latest_preferences() {
        let path = std::env::temp_dir().join(format!(
            "mcw-settings-merge-{}-{}.toml",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let barrier = std::sync::Barrier::new(4);
        std::thread::scope(|scope| {
            for operation in 0..4 {
                let path = &path;
                let barrier = &barrier;
                scope.spawn(move || {
                    barrier.wait();
                    update_at(path, |settings| match operation {
                        0 => settings.notifications_enabled = false,
                        1 => settings.sound_enabled = true,
                        2 => settings.profile = PrivacyProfile::Meeting,
                        3 => settings.history_enabled = false,
                        _ => unreachable!(),
                    })
                    .unwrap();
                });
            }
        });
        let saved = load_at(&path).unwrap();
        assert!(!saved.notifications_enabled);
        assert!(saved.sound_enabled);
        assert_eq!(saved.profile, PrivacyProfile::Meeting);
        assert!(!saved.history_enabled);
        fs::remove_file(&path).unwrap();
        fs::remove_file(path.with_extension("lock")).unwrap();
    }

    #[test]
    fn desktop_appearance_migrates_a_stable_settings_file_and_survives_reloads() {
        let directory = tempfile::tempdir().unwrap();
        let path = directory.path().join("settings.toml");
        fs::write(&path, "sound_enabled = true\nprofile = 'meeting'\n").unwrap();
        let initial = load_at(&path).unwrap();
        assert_eq!(initial.desktop.appearance, DesktopAppearance::default());
        let desktop_path = desktop_path(&path);
        for theme in [
            DesktopTheme::Dark,
            DesktopTheme::Light,
            DesktopTheme::System,
        ] {
            update_saved(&path, &desktop_path, |settings: &mut DesktopSettings| {
                settings.appearance = DesktopAppearance {
                    theme,
                    advanced: true,
                    last_page: DesktopPage::History,
                    onboarding_seen: true,
                };
                Ok(())
            })
            .unwrap();
            let reloaded = load_at(&path).unwrap();
            let desktop: DesktopSettings = read_toml(&desktop_path).unwrap();
            assert_eq!(desktop.appearance.theme, theme);
            assert_eq!(desktop.appearance.last_page, DesktopPage::History);
            assert!(desktop.appearance.advanced && desktop.appearance.onboarding_seen);
            assert!(reloaded.sound_enabled);
            assert_eq!(reloaded.profile, PrivacyProfile::Meeting);
        }
        assert_eq!(
            fs::read_to_string(&path).unwrap(),
            "sound_enabled = true\nprofile = 'meeting'\n"
        );
    }

    fn isolated_path(label: &str) -> PathBuf {
        std::env::temp_dir().join(format!(
            "mcw-settings-{label}-{}-{}.toml",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ))
    }

    #[test]
    fn checked_rejection_does_not_replace_file_or_leave_the_lock_owned() {
        let path = isolated_path("checked");
        let original = "# User comment must survive a rejected write\nnotifications_enabled = false\nsound_enabled = true\nhistory_enabled = false\nmute_on_lock = true\nblock_camera_on_lock = true\nrestore_on_unlock = false\nprofile = \"meeting\"\n";
        fs::write(&path, original).unwrap();
        let rejected = update_checked_at(&path, |settings| {
            settings.history_enabled = true;
            anyhow::bail!("stale expectation")
        });
        assert!(rejected.is_err());
        assert_eq!(fs::read(&path).unwrap(), original.as_bytes());
        let saved = update_checked_at(&path, |settings| {
            anyhow::ensure!(!settings.history_enabled);
            settings.history_enabled = true;
            Ok(())
        })
        .unwrap();
        assert!(saved.history_enabled);
        let stored = load_at(&path).unwrap();
        assert!(stored.history_enabled && stored.sound_enabled);
        assert!(!stored.notifications_enabled && !stored.restore_on_unlock);
        assert!(stored.mute_on_lock && stored.block_camera_on_lock);
        assert_eq!(stored.profile, PrivacyProfile::Meeting);
        fs::remove_file(&path).unwrap();
        fs::remove_file(path.with_extension("lock")).unwrap();
    }

    #[test]
    fn checked_change_never_replaces_an_invalid_store_with_defaults() {
        let path = isolated_path("invalid");
        let original = "history_enabled = \"not a boolean\"\n";
        fs::write(&path, original).unwrap();
        let called = std::cell::Cell::new(false);
        let result = update_checked_at(&path, |settings| {
            called.set(true);
            settings.notifications_enabled = false;
            Ok(())
        });
        assert!(result.is_err());
        assert!(!called.get());
        assert_eq!(fs::read(&path).unwrap(), original.as_bytes());
        fs::remove_file(&path).unwrap();
        fs::remove_file(path.with_extension("lock")).unwrap();
    }

    #[test]
    fn default_settings_omit_new_m3_fields_for_rollback_compatibility() {
        let serialized = toml::to_string_pretty(&Settings::default()).unwrap();
        for key in [
            "detailed_notifications",
            "sound_mic_start",
            "sound_cam_start",
            "sound_stop",
            "sound_protection",
            "network_correlation_enabled",
        ] {
            assert!(
                !serialized.contains(key),
                "unexpected key {key} in:\n{serialized}"
            );
        }
        let custom = Settings {
            detailed_notifications: true,
            sound_mic_start: false,
            network_correlation_enabled: true,
            ..Settings::default()
        };
        let encoded = toml::to_string_pretty(&custom).unwrap();
        let decoded: Settings = toml::from_str(&encoded).unwrap();
        assert_eq!(decoded, custom);
    }

    #[cfg(unix)]
    #[test]
    fn xdg_directories_require_absolute_paths_and_fall_back_to_home() {
        let home = OsStr::new("/home/test");
        assert_eq!(
            unix_app_dir(Some(OsStr::new("/custom/config")), None, ".config").unwrap(),
            PathBuf::from("/custom/config/MicCamWatch")
        );
        assert_eq!(
            unix_app_dir(Some(OsStr::new("relative")), Some(home), ".config").unwrap(),
            PathBuf::from("/home/test/.config/MicCamWatch")
        );
        assert_eq!(
            unix_app_dir(Some(OsStr::new("")), Some(home), ".local/share").unwrap(),
            PathBuf::from("/home/test/.local/share/MicCamWatch")
        );
        assert!(unix_app_dir(None, None, ".config").is_err());
        assert!(unix_app_dir(None, Some(OsStr::new("relative")), ".config").is_err());
    }
}
