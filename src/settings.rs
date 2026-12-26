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

impl DesktopSettings {
    /// Defaults for a brand-new installation when `desktop-settings.toml` does not exist yet.
    /// Native monochrome template icons are the macOS menu bar convention, while existing
    /// installations (including files that omit `monochrome_icons`) preserve their prior value.
    pub fn default_for_new_install() -> Self {
        Self {
            monochrome_icons: cfg!(target_os = "macos"),
            ..Self::default()
        }
    }
}

#[derive(Clone, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(default, deny_unknown_fields)]
struct PrivacyPreferences {
    pub detailed_notifications: bool,
    pub sound_mic_start: bool,
    pub sound_cam_start: bool,
    pub sound_stop: bool,
    pub sound_protection: bool,
    pub network_correlation_enabled: bool,
}

impl Default for PrivacyPreferences {
    fn default() -> Self {
        Self {
            detailed_notifications: false,
            sound_mic_start: true,
            sound_cam_start: true,
            sound_stop: false,
            sound_protection: true,
            network_correlation_enabled: false,
        }
    }
}

/// Migration reader for earlier v0.24.0 settings.toml files that stored the
/// six M3 preferences inline before they moved to privacy-settings.toml.
#[derive(Clone, Debug, Deserialize)]
#[serde(default, deny_unknown_fields)]
struct LegacyM3Settings {
    pub notifications_enabled: bool,
    pub detailed_notifications: bool,
    pub sound_enabled: bool,
    pub sound_mic_start: bool,
    pub sound_cam_start: bool,
    pub sound_stop: bool,
    pub sound_protection: bool,
    pub network_correlation_enabled: bool,
    pub show_ready: bool,
    pub history_enabled: bool,
    pub profile: PrivacyProfile,
    pub pause_notifications_until: Option<DateTime<Utc>>,
    pub mute_on_lock: bool,
    pub block_camera_on_lock: bool,
    pub restore_on_unlock: bool,
}

impl Default for LegacyM3Settings {
    fn default() -> Self {
        let base = Settings::default();
        Self {
            notifications_enabled: base.notifications_enabled,
            detailed_notifications: base.detailed_notifications,
            sound_enabled: base.sound_enabled,
            sound_mic_start: base.sound_mic_start,
            sound_cam_start: base.sound_cam_start,
            sound_stop: base.sound_stop,
            sound_protection: base.sound_protection,
            network_correlation_enabled: base.network_correlation_enabled,
            show_ready: base.show_ready,
            history_enabled: base.history_enabled,
            profile: base.profile,
            pause_notifications_until: base.pause_notifications_until,
            mute_on_lock: base.mute_on_lock,
            block_camera_on_lock: base.block_camera_on_lock,
            restore_on_unlock: base.restore_on_unlock,
        }
    }
}

#[derive(Clone, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(default, deny_unknown_fields)]
pub struct Settings {
    pub notifications_enabled: bool,
    // Stored in privacy-settings.toml so settings.toml always remains readable
    // by v0.18.1 and v0.23.0 (deny_unknown_fields) even when customized.
    #[serde(skip)]
    pub detailed_notifications: bool,
    pub sound_enabled: bool,
    #[serde(skip)]
    pub sound_mic_start: bool,
    #[serde(skip)]
    pub sound_cam_start: bool,
    #[serde(skip)]
    pub sound_stop: bool,
    #[serde(skip)]
    pub sound_protection: bool,
    #[serde(skip)]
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
        load_at(&settings_path()?)
    }

    pub fn load_desktop() -> Result<DesktopSettings> {
        load_desktop_at(&desktop_path(&settings_path()?))
    }

    pub fn load_all() -> Result<Self> {
        let path = settings_path()?;
        let mut settings = load_at(&path)?;
        settings.desktop = load_desktop_at(&desktop_path(&path))?;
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
        update_desktop_at(&path, &desktop_path(&path), change)
    }

    pub fn notifications_paused(&self) -> bool {
        self.pause_notifications_until
            .is_some_and(|until| until > Utc::now())
    }

    fn privacy_preferences(&self) -> PrivacyPreferences {
        PrivacyPreferences {
            detailed_notifications: self.detailed_notifications,
            sound_mic_start: self.sound_mic_start,
            sound_cam_start: self.sound_cam_start,
            sound_stop: self.sound_stop,
            sound_protection: self.sound_protection,
            network_correlation_enabled: self.network_correlation_enabled,
        }
    }

    fn apply_privacy_preferences(&mut self, prefs: PrivacyPreferences) {
        self.detailed_notifications = prefs.detailed_notifications;
        self.sound_mic_start = prefs.sound_mic_start;
        self.sound_cam_start = prefs.sound_cam_start;
        self.sound_stop = prefs.sound_stop;
        self.sound_protection = prefs.sound_protection;
        self.network_correlation_enabled = prefs.network_correlation_enabled;
    }
}

fn load_at(path: &std::path::Path) -> Result<Settings> {
    let (settings, _, _) = read_settings_with_privacy(path)?;
    Ok(settings)
}

fn desktop_path(path: &std::path::Path) -> PathBuf {
    // Keep a stable-format settings.toml readable by v0.22.2 after MSI recovery.
    path.with_file_name("desktop-settings.toml")
}

fn privacy_path(path: &std::path::Path) -> PathBuf {
    // Keep settings.toml strictly compatible with v0.18.1 and v0.23.0 even
    // when M3/M4 preferences are set to non-default values.
    path.with_file_name("privacy-settings.toml")
}

fn read_settings_with_privacy(
    path: &std::path::Path,
) -> Result<(Settings, PrivacyPreferences, bool)> {
    let (mut settings, migrated) = match fs::read_to_string(path) {
        Ok(contents) => match toml::from_str::<Settings>(&contents) {
            Ok(parsed) => (parsed, false),
            Err(strict_err) => match toml::from_str::<LegacyM3Settings>(&contents) {
                Ok(legacy) => {
                    let mut migrated = Settings {
                        notifications_enabled: legacy.notifications_enabled,
                        sound_enabled: legacy.sound_enabled,
                        show_ready: legacy.show_ready,
                        history_enabled: legacy.history_enabled,
                        profile: legacy.profile,
                        pause_notifications_until: legacy.pause_notifications_until,
                        mute_on_lock: legacy.mute_on_lock,
                        block_camera_on_lock: legacy.block_camera_on_lock,
                        restore_on_unlock: legacy.restore_on_unlock,
                        ..Settings::default()
                    };
                    migrated.apply_privacy_preferences(PrivacyPreferences {
                        detailed_notifications: legacy.detailed_notifications,
                        sound_mic_start: legacy.sound_mic_start,
                        sound_cam_start: legacy.sound_cam_start,
                        sound_stop: legacy.sound_stop,
                        sound_protection: legacy.sound_protection,
                        network_correlation_enabled: legacy.network_correlation_enabled,
                    });
                    (migrated, true)
                }
                Err(_) => {
                    return Err(strict_err)
                        .with_context(|| format!("invalid settings {}", path.display()));
                }
            },
        },
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => (Settings::default(), false),
        Err(error) => {
            return Err(error)
                .with_context(|| format!("failed to read settings {}", path.display()));
        }
    };
    let sidecar = privacy_path(path);
    let sidecar_exists = sidecar.exists();
    let base_privacy = if sidecar_exists {
        let prefs: PrivacyPreferences = read_toml(&sidecar)?;
        settings.apply_privacy_preferences(prefs.clone());
        prefs
    } else {
        settings.privacy_preferences()
    };
    Ok((settings, base_privacy, migrated))
}

fn load_desktop_at(path: &std::path::Path) -> Result<DesktopSettings> {
    match fs::read_to_string(path) {
        Ok(contents) => toml::from_str(&contents)
            .with_context(|| format!("invalid settings {}", path.display())),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
            Ok(DesktopSettings::default_for_new_install())
        }
        Err(error) => {
            Err(error).with_context(|| format!("failed to read settings {}", path.display()))
        }
    }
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
    fs::create_dir_all(path.parent().context("settings path has no parent")?)?;
    let mut options = fs::OpenOptions::new();
    options.read(true).write(true).create(true).truncate(false);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options
            .mode(0o600)
            .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC);
    }
    let lock = options
        .open(path.with_extension("lock"))
        .context("cannot open settings lock")?;
    lock.lock().context("cannot lock settings")?;
    let (mut settings, prev_privacy, migrated) = read_settings_with_privacy(path)?;
    change(&mut settings)?;
    let next_privacy = settings.privacy_preferences();
    if migrated || next_privacy != prev_privacy {
        save_at(&next_privacy, &privacy_path(path))?;
    }
    save_at(&settings, path)?;
    Ok(settings)
}

fn update_desktop_at(
    lock_path: &std::path::Path,
    path: &std::path::Path,
    change: impl FnOnce(&mut DesktopSettings) -> Result<()>,
) -> Result<DesktopSettings> {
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
    let lock = options
        .open(lock_path.with_extension("lock"))
        .context("cannot open settings lock")?;
    lock.lock().context("cannot lock settings")?;
    let mut settings = load_desktop_at(path)?;
    change(&mut settings)?;
    save_at(&settings, path)?;
    Ok(settings)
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

    #[test]
    fn desktop_monochrome_default_applies_only_to_new_installs_and_never_overwrites_existing() {
        let directory = tempfile::tempdir().unwrap();
        let lock_path = directory.path().join("settings.toml");
        let desktop_file = desktop_path(&lock_path);

        // 1. Fresh install (file does not exist yet): macOS defaults to monochrome; Windows/Linux stay false.
        let fresh = load_desktop_at(&desktop_file).unwrap();
        assert_eq!(fresh.monochrome_icons, cfg!(target_os = "macos"));

        // 2. Updating another field on a fresh install persists that initial default.
        let initialized = update_desktop_at(&lock_path, &desktop_file, |s| {
            s.appearance.theme = DesktopTheme::Dark;
            Ok(())
        })
        .unwrap();
        assert_eq!(initialized.monochrome_icons, cfg!(target_os = "macos"));
        assert_eq!(
            load_desktop_at(&desktop_file).unwrap().monochrome_icons,
            cfg!(target_os = "macos")
        );

        // 3. Explicit false is preserved across reload and unrelated updates.
        update_desktop_at(&lock_path, &desktop_file, |s| {
            s.monochrome_icons = false;
            Ok(())
        })
        .unwrap();
        assert!(!load_desktop_at(&desktop_file).unwrap().monochrome_icons);
        update_desktop_at(&lock_path, &desktop_file, |s| {
            s.appearance.theme = DesktopTheme::Light;
            Ok(())
        })
        .unwrap();
        assert!(!load_desktop_at(&desktop_file).unwrap().monochrome_icons);

        // 4. Explicit true is preserved across reload and unrelated updates.
        update_desktop_at(&lock_path, &desktop_file, |s| {
            s.monochrome_icons = true;
            Ok(())
        })
        .unwrap();
        assert!(load_desktop_at(&desktop_file).unwrap().monochrome_icons);

        // 5. Legacy desktop-settings.toml without monochrome_icons stays false (never flipped on migration).
        fs::write(
            &desktop_file,
            "automatic_updates = true\n\n[appearance]\ntheme = \"dark\"\nadvanced = false\nlast_page = \"overview\"\nonboarding_seen = true\n",
        )
        .unwrap();
        let migrated = load_desktop_at(&desktop_file).unwrap();
        assert!(!migrated.monochrome_icons);
        assert!(migrated.automatic_updates);
        assert_eq!(migrated.appearance.theme, DesktopTheme::Dark);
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
    fn customized_m3_fields_stay_in_sidecar_and_migrate_safely_for_v023_rollback() {
        #[derive(Debug, Deserialize, PartialEq)]
        #[serde(default, deny_unknown_fields)]
        struct V023Settings {
            notifications_enabled: bool,
            sound_enabled: bool,
            show_ready: bool,
            history_enabled: bool,
            profile: PrivacyProfile,
            pause_notifications_until: Option<DateTime<Utc>>,
            mute_on_lock: bool,
            block_camera_on_lock: bool,
            restore_on_unlock: bool,
        }
        impl Default for V023Settings {
            fn default() -> Self {
                Self {
                    notifications_enabled: true,
                    sound_enabled: false,
                    show_ready: false,
                    history_enabled: true,
                    profile: PrivacyProfile::Balanced,
                    pause_notifications_until: None,
                    mute_on_lock: false,
                    block_camera_on_lock: false,
                    restore_on_unlock: true,
                }
            }
        }

        let path = isolated_path("m3-sidecar");
        let sidecar = privacy_path(&path);
        // 1. All 6 new M3 fields set to NON-DEFAULT values stay out of settings.toml.
        update_at(&path, |s| {
            s.sound_enabled = true;
            s.detailed_notifications = true;
            s.sound_mic_start = false;
            s.sound_cam_start = false;
            s.sound_stop = true;
            s.sound_protection = false;
            s.network_correlation_enabled = true;
        })
        .unwrap();
        let raw_base = fs::read_to_string(&path).unwrap();
        for key in [
            "detailed_notifications",
            "sound_mic_start",
            "sound_cam_start",
            "sound_stop",
            "sound_protection",
            "network_correlation_enabled",
        ] {
            assert!(
                !raw_base.contains(key),
                "unexpected key {key} in:\n{raw_base}"
            );
        }
        // v0.23.0 strict deny_unknown_fields parser reads settings.toml cleanly.
        let v023: V023Settings = toml::from_str(&raw_base).unwrap();
        assert!(v023.sound_enabled);
        // Reloading v0.24.0 keeps ALL 6 customized non-default values.
        let reloaded = load_at(&path).unwrap();
        assert!(reloaded.detailed_notifications);
        assert!(!reloaded.sound_mic_start);
        assert!(!reloaded.sound_cam_start);
        assert!(reloaded.sound_stop);
        assert!(!reloaded.sound_protection);
        assert!(reloaded.network_correlation_enabled);

        // 2. Migrating an earlier v0.24.0 inline settings.toml preserves every value
        //    and rewrites settings.toml into pure v0.23.0 format.
        let _ = fs::remove_file(&sidecar);
        fs::write(
            &path,
            "notifications_enabled = false\n\
             detailed_notifications = true\n\
             sound_enabled = true\n\
             sound_mic_start = false\n\
             sound_cam_start = false\n\
             sound_stop = true\n\
             sound_protection = false\n\
             network_correlation_enabled = true\n\
             show_ready = true\n\
             history_enabled = false\n\
             profile = \"private\"\n\
             mute_on_lock = true\n\
             block_camera_on_lock = true\n\
             restore_on_unlock = false\n",
        )
        .unwrap();
        let migrated = load_at(&path).unwrap();
        assert!(!migrated.notifications_enabled);
        assert!(migrated.detailed_notifications);
        assert!(!migrated.sound_mic_start);
        assert!(migrated.sound_stop);
        assert!(migrated.network_correlation_enabled);
        assert_eq!(migrated.profile, PrivacyProfile::Private);
        update_at(&path, |s| s.show_ready = false).unwrap();
        let cleaned = fs::read_to_string(&path).unwrap();
        let v023_after: V023Settings = toml::from_str(&cleaned).unwrap();
        assert!(!v023_after.notifications_enabled);
        assert!(!v023_after.show_ready);
        assert_eq!(v023_after.profile, PrivacyProfile::Private);
        assert!(v023_after.mute_on_lock);
        assert!(v023_after.block_camera_on_lock);
        let after = load_at(&path).unwrap();
        assert!(after.detailed_notifications);
        assert!(!after.sound_mic_start);
        assert!(!after.sound_cam_start);
        assert!(after.sound_stop);
        assert!(!after.sound_protection);
        assert!(after.network_correlation_enabled);

        let _ = fs::remove_file(&path);
        let _ = fs::remove_file(&sidecar);
        let _ = fs::remove_file(path.with_extension("lock"));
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
