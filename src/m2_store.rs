//! Sidecar persistent store for v0.25.0 Mission 2 user preferences:
//! - Favorite applications (stable IDs only; never modifies OS permissions)
//! - Per-application notification & sound overrides (inherit global defaults)
//! - Native keyboard shortcut preferences (disabled by default, conflict-checked)
//!
//! Stored in `m2-preferences.json` alongside `settings.toml` so rolling back
//! to v0.24.0 leaves `settings.toml`, `desktop-settings.toml`, and
//! `privacy-settings.toml` completely untouched and readable.

use crate::{
    model::Resource,
    rules::{AppIdentity, AppIdentityKind, AppRule, DiscoveredApp},
};
use anyhow::{Context, Result, ensure};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
#[cfg(windows)]
use std::os::windows::ffi::OsStrExt;
use std::{
    collections::BTreeSet,
    fs,
    io::Write,
    path::{Path, PathBuf},
    sync::{
        Mutex, OnceLock,
        atomic::{AtomicU64, Ordering},
    },
    time::SystemTime,
};
#[cfg(windows)]
use windows::{
    Win32::Storage::FileSystem::{MOVEFILE_REPLACE_EXISTING, MOVEFILE_WRITE_THROUGH, MoveFileExW},
    core::PCWSTR,
};

pub const M2_PREFS_SCHEMA_VERSION: u32 = 1;
pub const MAX_FAVORITES: usize = 32;
pub const MAX_APP_ALERT_PREFS: usize = 128;
pub const MAX_SHORTCUT_LEN: usize = 64;

static TEMP_COUNTER: AtomicU64 = AtomicU64::new(0);

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct FavoriteApp {
    pub app: AppIdentity,
    pub added_at: DateTime<Utc>,
}

#[derive(Clone, Copy, Debug, Deserialize, Serialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum FavoriteAvailability {
    Available,
    UnavailableOrUninstalled,
    Unidentifiable,
}

/// Read-only enriched view of a favorite app for GUI, tray, CLI, and TUI.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct FavoriteEntry {
    pub app: AppIdentity,
    pub added_at: DateTime<Utc>,
    pub availability: FavoriteAvailability,
    pub controllable: bool,
    pub microphone_consent: Option<String>,
    pub camera_consent: Option<String>,
    pub active_rule_count: usize,
    pub active_rule_effective: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub unavailable_reason: Option<String>,
}

/// Per-application notification and sound preferences.
/// `None` means "inherit global default". Critical protection errors always
/// bypass these activity-alert overrides.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct AppAlertPref {
    pub app_id: String,
    pub display_name: String,
    #[serde(default)]
    pub mic_notifications: Option<bool>,
    #[serde(default)]
    pub cam_notifications: Option<bool>,
    #[serde(default)]
    pub sound_start: Option<bool>,
    #[serde(default)]
    pub sound_stop: Option<bool>,
}

impl AppAlertPref {
    pub fn is_all_default(&self) -> bool {
        self.mic_notifications.is_none()
            && self.cam_notifications.is_none()
            && self.sound_start.is_none()
            && self.sound_stop.is_none()
    }

    pub fn validate(&self) -> Result<()> {
        validate_stable_app_id(&self.app_id)?;
        ensure!(
            !self.display_name.trim().is_empty()
                && self.display_name.len() <= 256
                && !self.display_name.chars().any(char::is_control),
            "invalid application display name"
        );
        Ok(())
    }
}

/// Optional native keyboard shortcuts. All disabled (`None`) by default.
#[derive(Clone, Debug, Default, Deserialize, Serialize, PartialEq, Eq)]
#[serde(default)]
pub struct ShortcutConfig {
    pub open_app: Option<String>,
    pub manual_lock: Option<String>,
    pub quick_controls: Option<String>,
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct ShortcutCapability {
    pub platform: &'static str,
    pub global_shortcuts_supported: bool,
    pub mechanism: &'static str,
    pub requires_intrusive_permission: bool,
    pub limitation: &'static str,
}

pub fn shortcut_capability() -> ShortcutCapability {
    #[cfg(windows)]
    return ShortcutCapability {
        platform: "windows",
        global_shortcuts_supported: true,
        mechanism: "win32_register_hotkey",
        requires_intrusive_permission: false,
        limitation: "Uses native Win32 RegisterHotKey inside the tray loop (no global keyboard hook). Shortcuts held by another application report a conflict.",
    };
    #[cfg(target_os = "macos")]
    return ShortcutCapability {
        platform: "macos",
        global_shortcuts_supported: false,
        mechanism: "none_no_event_tap",
        requires_intrusive_permission: false,
        limitation: "Global shortcuts are disabled on macOS to avoid legacy Carbon APIs or intrusive CGEventTap/Accessibility/Input Monitoring permissions. Use the menu bar or CLI instead.",
    };
    #[cfg(target_os = "linux")]
    return ShortcutCapability {
        platform: "linux",
        global_shortcuts_supported: false,
        mechanism: "none_wayland_x11_portable",
        requires_intrusive_permission: false,
        limitation: "Portable global shortcuts require desktop-specific Wayland GlobalShortcuts portals or X11 grabs that are not uniformly available across sessions. Use the tray or CLI instead.",
    };
}

/// Parsed representation of a safe hotkey combo (e.g. `Ctrl+Alt+Shift+M`).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ParsedShortcut {
    pub ctrl: bool,
    pub alt: bool,
    pub shift: bool,
    pub super_key: bool,
    pub key: String,
}

impl ParsedShortcut {
    pub fn canonical(&self) -> String {
        let mut parts = Vec::with_capacity(5);
        if self.ctrl {
            parts.push("Ctrl");
        }
        if self.alt {
            parts.push("Alt");
        }
        if self.shift {
            parts.push("Shift");
        }
        if self.super_key {
            parts.push("Super");
        }
        parts.push(&self.key);
        parts.join("+")
    }
}

/// Parse and validate a global shortcut string.
/// Requires at least one non-Shift modifier (`Ctrl`, `Alt`, or `Super`) and a
/// single supported key (`A`-`Z`, `0`-`9`, `F1`-`F12`).
pub fn parse_shortcut(raw: &str) -> Result<ParsedShortcut> {
    let trimmed = raw.trim();
    ensure!(
        !trimmed.is_empty() && trimmed.len() <= MAX_SHORTCUT_LEN,
        "shortcut must be 1..={MAX_SHORTCUT_LEN} characters"
    );
    ensure!(
        !trimmed.chars().any(char::is_control),
        "shortcut contains control characters"
    );
    let tokens: Vec<&str> = trimmed.split('+').map(str::trim).collect();
    ensure!(
        tokens.len() >= 2 && tokens.len() <= 5,
        "shortcut must include modifier(s) and one key"
    );
    let mut ctrl = false;
    let mut alt = false;
    let mut shift = false;
    let mut super_key = false;
    for token in &tokens[..tokens.len() - 1] {
        match token.to_ascii_lowercase().as_str() {
            "ctrl" | "control" => {
                ensure!(!ctrl, "duplicate Ctrl modifier");
                ctrl = true;
            }
            "alt" | "option" => {
                ensure!(!alt, "duplicate Alt modifier");
                alt = true;
            }
            "shift" => {
                ensure!(!shift, "duplicate Shift modifier");
                shift = true;
            }
            "super" | "win" | "meta" | "cmd" | "command" => {
                ensure!(!super_key, "duplicate Super/Win modifier");
                super_key = true;
            }
            other => anyhow::bail!("unsupported shortcut modifier '{other}'"),
        }
    }
    ensure!(
        ctrl || alt || super_key,
        "global shortcut requires at least Ctrl, Alt, or Super"
    );
    let key_raw = tokens[tokens.len() - 1];
    let key = normalize_key(key_raw)?;
    Ok(ParsedShortcut {
        ctrl,
        alt,
        shift,
        super_key,
        key,
    })
}

fn normalize_key(raw: &str) -> Result<String> {
    let upper = raw.to_ascii_uppercase();
    if upper.len() == 1 {
        let ch = upper.as_bytes()[0];
        if ch.is_ascii_alphanumeric() {
            return Ok(upper);
        }
    }
    if let Some(rest) = upper.strip_prefix('F')
        && let Ok(num) = rest.parse::<u8>()
        && (1..=12).contains(&num)
    {
        return Ok(format!("F{num}"));
    }
    anyhow::bail!("unsupported shortcut key '{raw}' (expected A-Z, 0-9, or F1-F12)")
}

impl ShortcutConfig {
    /// Normalize and verify there are no duplicate conflicts between actions.
    /// Returns a list of `(action, conflicting_action)` pairs if any collide.
    pub fn validate_and_normalize(&self) -> Result<(Self, Vec<(String, String)>)> {
        let mut normalized = Self::default();
        let mut seen: Vec<(&'static str, String)> = Vec::new();
        let mut conflicts = Vec::new();

        for (action, value) in [
            ("open_app", &self.open_app),
            ("manual_lock", &self.manual_lock),
            ("quick_controls", &self.quick_controls),
        ] {
            let clean = match value.as_deref().map(str::trim) {
                None | Some("") => None,
                Some(raw) => {
                    let parsed = parse_shortcut(raw)?;
                    let canon = parsed.canonical();
                    if let Some((other, _)) = seen.iter().find(|(_, existing)| existing == &canon) {
                        conflicts.push((action.to_owned(), (*other).to_owned()));
                    } else {
                        seen.push((action, canon.clone()));
                    }
                    Some(canon)
                }
            };
            match action {
                "open_app" => normalized.open_app = clean,
                "manual_lock" => normalized.manual_lock = clean,
                "quick_controls" => normalized.quick_controls = clean,
                _ => unreachable!(),
            }
        }
        Ok((normalized, conflicts))
    }
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
#[serde(default)]
pub struct M2Preferences {
    pub version: u32,
    pub favorites: Vec<FavoriteApp>,
    pub app_alerts: Vec<AppAlertPref>,
    pub shortcuts: ShortcutConfig,
}

impl Default for M2Preferences {
    fn default() -> Self {
        Self {
            version: M2_PREFS_SCHEMA_VERSION,
            favorites: Vec::new(),
            app_alerts: Vec::new(),
            shortcuts: ShortcutConfig::default(),
        }
    }
}

impl M2Preferences {
    pub fn validate(&self) -> Result<()> {
        ensure!(
            self.version == M2_PREFS_SCHEMA_VERSION,
            "unsupported m2 preferences schema version {}",
            self.version
        );
        ensure!(
            self.favorites.len() <= MAX_FAVORITES,
            "favorites exceeds maximum of {MAX_FAVORITES}"
        );
        let mut fav_ids = BTreeSet::new();
        for fav in &self.favorites {
            fav.app.validate()?;
            validate_stable_app_id(&fav.app.id)?;
            ensure!(
                fav_ids.insert(fav.app.id.to_ascii_lowercase()),
                "duplicate favorite app id '{}'",
                fav.app.id
            );
        }
        ensure!(
            self.app_alerts.len() <= MAX_APP_ALERT_PREFS,
            "per-app alert preferences exceed maximum of {MAX_APP_ALERT_PREFS}"
        );
        let mut alert_ids = BTreeSet::new();
        for pref in &self.app_alerts {
            pref.validate()?;
            ensure!(
                alert_ids.insert(pref.app_id.to_ascii_lowercase()),
                "duplicate app alert preference '{}'",
                pref.app_id
            );
        }
        let _ = self.shortcuts.validate_and_normalize()?;
        Ok(())
    }

    pub fn add_favorite(&mut self, app: AppIdentity) -> Result<bool> {
        app.validate()?;
        validate_stable_app_id(&app.id)?;
        if self
            .favorites
            .iter()
            .any(|fav| fav.app.id.eq_ignore_ascii_case(&app.id))
        {
            return Ok(false);
        }
        ensure!(
            self.favorites.len() < MAX_FAVORITES,
            "cannot add more than {MAX_FAVORITES} favorites"
        );
        self.favorites.push(FavoriteApp {
            app,
            added_at: Utc::now(),
        });
        Ok(true)
    }

    pub fn remove_favorite(&mut self, app_id: &str) -> bool {
        let before = self.favorites.len();
        self.favorites
            .retain(|fav| !fav.app.id.eq_ignore_ascii_case(app_id));
        self.favorites.len() != before
    }

    pub fn set_app_alert(&mut self, pref: AppAlertPref) -> Result<()> {
        pref.validate()?;
        if pref.is_all_default() {
            self.app_alerts
                .retain(|existing| !existing.app_id.eq_ignore_ascii_case(&pref.app_id));
            return Ok(());
        }
        if let Some(existing) = self
            .app_alerts
            .iter_mut()
            .find(|item| item.app_id.eq_ignore_ascii_case(&pref.app_id))
        {
            *existing = pref;
            return Ok(());
        }
        ensure!(
            self.app_alerts.len() < MAX_APP_ALERT_PREFS,
            "cannot store more than {MAX_APP_ALERT_PREFS} per-app alert preferences"
        );
        self.app_alerts.push(pref);
        Ok(())
    }

    pub fn reset_app_alert(&mut self, app_id: &str) -> bool {
        let before = self.app_alerts.len();
        self.app_alerts
            .retain(|item| !item.app_id.eq_ignore_ascii_case(app_id));
        self.app_alerts.len() != before
    }

    pub fn alert_pref_for(&self, candidate_id: &str) -> Option<&AppAlertPref> {
        let trimmed = candidate_id.trim();
        if trimmed.is_empty() {
            return None;
        }
        self.app_alerts
            .iter()
            .find(|item| item.app_id.eq_ignore_ascii_case(trimmed))
    }

    /// Resolve whether an activity notification should be delivered for a resource
    /// and app identifier. Falls back to `global_default` when no override exists.
    pub fn should_notify(
        &self,
        app_id: Option<&str>,
        resource: Resource,
        global_default: bool,
    ) -> bool {
        if !global_default {
            return false;
        }
        let Some(id) = app_id else {
            return true;
        };
        match self.alert_pref_for(id) {
            Some(pref) => match resource {
                Resource::Microphone => pref.mic_notifications.unwrap_or(true),
                Resource::Camera => pref.cam_notifications.unwrap_or(true),
            },
            None => true,
        }
    }

    /// Resolve whether a start/stop sound should play for an app identifier.
    /// Falls back to `global_default` when no override exists.
    pub fn should_play_sound(
        &self,
        app_id: Option<&str>,
        is_start: bool,
        global_default: bool,
    ) -> bool {
        if !global_default {
            return false;
        }
        let Some(id) = app_id else {
            return true;
        };
        match self.alert_pref_for(id) {
            Some(pref) => {
                let setting = if is_start {
                    pref.sound_start
                } else {
                    pref.sound_stop
                };
                setting.unwrap_or(true)
            }
            None => true,
        }
    }
}

/// Reject PIDs, empty IDs, or obviously ambiguous bare names so favorites and
/// per-app alert rules stay bound to stable app identities.
pub fn validate_stable_app_id(id: &str) -> Result<()> {
    let trimmed = id.trim();
    ensure!(
        !trimmed.is_empty() && trimmed.len() <= 512 && !trimmed.chars().any(char::is_control),
        "invalid stable application identifier"
    );
    ensure!(
        !trimmed.bytes().all(|b| b.is_ascii_digit()),
        "application identifier cannot be a bare PID"
    );
    ensure!(
        !trimmed.eq_ignore_ascii_case("unknown")
            && !trimmed.eq_ignore_ascii_case("unattributed")
            && !trimmed.eq_ignore_ascii_case("unknown camera client"),
        "unidentifiable application cannot be pinned or customized"
    );
    Ok(())
}

/// Extract the best stable identifier from an observed access, returning `None`
/// when only an unattributed label or bare PID is available.
pub fn stable_app_id_from_access(application: &str, executable: Option<&str>) -> Option<String> {
    if crate::app_names::is_unattributed(application) {
        return None;
    }
    if let Some(exe) = executable.map(str::trim).filter(|s| !s.is_empty())
        && validate_stable_app_id(exe).is_ok()
    {
        return Some(exe.to_owned());
    }
    let app = application.trim();
    if (app.contains('_') || app.contains('.'))
        && !app.contains(' ')
        && validate_stable_app_id(app).is_ok()
    {
        return Some(app.to_owned());
    }
    None
}

/// Enrich stored favorites against discovered native apps and saved rules.
pub fn enrich_favorites(
    favorites: &[FavoriteApp],
    discovered: &[DiscoveredApp],
    rules: &[AppRule],
) -> Vec<FavoriteEntry> {
    favorites
        .iter()
        .map(|fav| {
            let matching_app = discovered
                .iter()
                .find(|d| d.app.id.eq_ignore_ascii_case(&fav.app.id));
            let matching_rules: Vec<_> = rules
                .iter()
                .filter(|r| r.app.id.eq_ignore_ascii_case(&fav.app.id))
                .collect();
            let active_rule_effective = matching_rules
                .first()
                .and_then(|r| serde_json::to_value(r.effective).ok())
                .and_then(|v| v.as_str().map(str::to_owned));

            let (availability, controllable, mic_consent, cam_consent, reason) = match matching_app
            {
                Some(app) => (
                    FavoriteAvailability::Available,
                    app.controllable,
                    app.microphone_consent.clone(),
                    app.camera_consent.clone(),
                    app.unavailable_reason.clone(),
                ),
                None => {
                    let is_path_present = matches!(
                        fav.app.kind,
                        AppIdentityKind::WindowsNonPackagedExe | AppIdentityKind::LinuxExecutable
                    ) && Path::new(&fav.app.id).exists();
                    if is_path_present {
                        (
                            FavoriteAvailability::Available,
                            false,
                            None,
                            None,
                            Some("Per-app blocking unavailable for this executable".to_owned()),
                        )
                    } else if crate::app_names::is_unattributed(&fav.app.display_name)
                        || validate_stable_app_id(&fav.app.id).is_err()
                    {
                        (
                            FavoriteAvailability::Unidentifiable,
                            false,
                            None,
                            None,
                            Some("Application cannot be reliably identified".to_owned()),
                        )
                    } else {
                        (
                            FavoriteAvailability::UnavailableOrUninstalled,
                            false,
                            None,
                            None,
                            Some("Application is not currently installed or available".to_owned()),
                        )
                    }
                }
            };
            FavoriteEntry {
                app: fav.app.clone(),
                added_at: fav.added_at,
                availability,
                controllable,
                microphone_consent: mic_consent,
                camera_consent: cam_consent,
                active_rule_count: matching_rules.len(),
                active_rule_effective,
                unavailable_reason: reason,
            }
        })
        .collect()
}

pub fn preferences_path() -> Result<PathBuf> {
    Ok(crate::settings::config_dir()?.join("m2-preferences.json"))
}

pub fn load_at(path: &Path) -> Result<M2Preferences> {
    let bytes = match fs::read(path) {
        Ok(bytes) => bytes,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
            return Ok(M2Preferences::default());
        }
        Err(error) => {
            return Err(error).with_context(|| format!("failed to read {}", path.display()));
        }
    };
    ensure!(
        bytes.len() <= 512 * 1024,
        "m2 preferences file exceeds 512 KiB"
    );
    let prefs: M2Preferences =
        serde_json::from_slice(&bytes).with_context(|| format!("invalid {}", path.display()))?;
    prefs.validate()?;
    Ok(prefs)
}

pub fn load() -> Result<M2Preferences> {
    load_at(&preferences_path()?)
}

#[derive(Default)]
struct CachedPrefs {
    stamp: Option<(Option<SystemTime>, u64)>,
    prefs: M2Preferences,
}

/// Lightweight cached read for hot notification/sound paths so idle monitoring
/// performs zero redundant JSON parses or disk writes.
pub fn load_cached() -> M2Preferences {
    static CACHE: OnceLock<Mutex<CachedPrefs>> = OnceLock::new();
    let Ok(path) = preferences_path() else {
        return M2Preferences::default();
    };
    let stamp = fs::metadata(&path)
        .ok()
        .map(|meta| (meta.modified().ok(), meta.len()));
    let cache = CACHE.get_or_init(|| Mutex::new(CachedPrefs::default()));
    let Ok(mut guard) = cache.lock() else {
        return M2Preferences::default();
    };
    if guard.stamp == stamp && stamp.is_some() {
        return guard.prefs.clone();
    }
    if stamp.is_none() {
        guard.stamp = None;
        guard.prefs = M2Preferences::default();
        return guard.prefs.clone();
    }
    let loaded = load_at(&path).unwrap_or_default();
    guard.stamp = stamp;
    guard.prefs = loaded.clone();
    loaded
}

pub fn update_checked_at(
    path: &Path,
    change: impl FnOnce(&mut M2Preferences) -> Result<()>,
) -> Result<M2Preferences> {
    let parent = path.parent().context("m2 preferences path has no parent")?;
    fs::create_dir_all(parent)?;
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
        .context("cannot open m2 preferences lock")?;
    lock.lock().context("cannot lock m2 preferences")?;
    let mut prefs = load_at(path)?;
    change(&mut prefs)?;
    prefs.validate()?;
    save_at(path, &prefs)?;
    Ok(prefs)
}

pub fn update_checked(
    change: impl FnOnce(&mut M2Preferences) -> Result<()>,
) -> Result<M2Preferences> {
    update_checked_at(&preferences_path()?, change)
}

pub fn save_at(path: &Path, prefs: &M2Preferences) -> Result<()> {
    prefs.validate()?;
    let parent = path.parent().context("m2 preferences path has no parent")?;
    fs::create_dir_all(parent)?;
    let payload = serde_json::to_vec_pretty(prefs)?;
    let seq = TEMP_COUNTER.fetch_add(1, Ordering::Relaxed);
    let tmp = path.with_extension(format!("json.{}.{seq}.tmp", std::process::id()));
    let result: Result<()> = (|| {
        let mut file = fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&tmp)?;
        file.write_all(&payload)?;
        file.sync_all()?;
        drop(file);
        #[cfg(windows)]
        {
            let from: Vec<u16> = tmp.as_os_str().encode_wide().chain(Some(0)).collect();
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
        fs::rename(&tmp, path)?;
        Ok(())
    })();
    if result.is_err() {
        let _ = fs::remove_file(&tmp);
    }
    result.with_context(|| format!("failed to replace {}", path.display()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::rules::AppIdentityKind;

    fn sample_app(id: &str, name: &str) -> AppIdentity {
        AppIdentity {
            kind: AppIdentityKind::WindowsPackageFamily,
            id: id.to_owned(),
            display_name: name.to_owned(),
        }
    }

    #[test]
    fn favorites_persist_atomically_and_reject_pids_and_duplicates() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("m2-preferences.json");
        let saved = update_checked_at(&path, |p| {
            assert!(p.add_favorite(sample_app(
                "Microsoft.WindowsCamera_8wekyb3d8bbwe",
                "Camera"
            ))?);
            assert!(!p.add_favorite(sample_app(
                "microsoft.windowscamera_8wekyb3d8bbwe",
                "Camera"
            ))?);
            Ok(())
        })
        .unwrap();
        assert_eq!(saved.favorites.len(), 1);
        let reloaded = load_at(&path).unwrap();
        assert_eq!(reloaded.favorites.len(), 1);

        assert!(validate_stable_app_id("12345").is_err());
        assert!(validate_stable_app_id("unknown").is_err());
        assert!(validate_stable_app_id("unknown camera client").is_err());

        let removed = update_checked_at(&path, |p| {
            assert!(p.remove_favorite("Microsoft.WindowsCamera_8wekyb3d8bbwe"));
            assert!(!p.remove_favorite("missing"));
            Ok(())
        })
        .unwrap();
        assert!(removed.favorites.is_empty());
    }

    #[test]
    fn per_app_alert_preferences_inherit_globals_and_reset_cleanly() {
        let mut prefs = M2Preferences::default();
        assert!(prefs.should_notify(Some("App.One_123"), Resource::Microphone, true));
        assert!(!prefs.should_notify(Some("App.One_123"), Resource::Microphone, false));

        prefs
            .set_app_alert(AppAlertPref {
                app_id: "App.One_123".into(),
                display_name: "App One".into(),
                mic_notifications: Some(false),
                cam_notifications: None,
                sound_start: Some(false),
                sound_stop: Some(true),
            })
            .unwrap();
        assert!(!prefs.should_notify(Some("App.One_123"), Resource::Microphone, true));
        assert!(prefs.should_notify(Some("App.One_123"), Resource::Camera, true));
        assert!(!prefs.should_play_sound(Some("App.One_123"), true, true));
        assert!(prefs.should_play_sound(Some("App.One_123"), false, true));
        assert!(prefs.should_notify(Some("App.Other_456"), Resource::Microphone, true));

        assert!(prefs.reset_app_alert("App.One_123"));
        assert!(prefs.app_alerts.is_empty());
        assert!(prefs.should_notify(Some("App.One_123"), Resource::Microphone, true));
    }

    #[test]
    fn shortcuts_validate_modifiers_and_detect_conflicts() {
        assert!(parse_shortcut("M").is_err());
        assert!(parse_shortcut("Shift+M").is_err());
        assert!(parse_shortcut("Ctrl+Alt+InvalidKey").is_err());
        let parsed = parse_shortcut("control + shift + l").unwrap();
        assert_eq!(parsed.canonical(), "Ctrl+Shift+L");

        let cfg = ShortcutConfig {
            open_app: Some("Ctrl+Alt+M".into()),
            manual_lock: Some("alt+ctrl+m".into()),
            quick_controls: None,
        };
        let (norm, conflicts) = cfg.validate_and_normalize().unwrap();
        assert_eq!(norm.open_app.as_deref(), Some("Ctrl+Alt+M"));
        assert_eq!(conflicts.len(), 1);
        assert_eq!(
            conflicts[0],
            ("manual_lock".to_owned(), "open_app".to_owned())
        );
    }

    #[test]
    fn enrich_favorites_marks_missing_apps_as_unavailable() {
        let favs = vec![FavoriteApp {
            app: sample_app("Missing.App_8wekyb3d8bbwe", "Missing App"),
            added_at: Utc::now(),
        }];
        let enriched = enrich_favorites(&favs, &[], &[]);
        assert_eq!(enriched.len(), 1);
        assert_eq!(
            enriched[0].availability,
            FavoriteAvailability::UnavailableOrUninstalled
        );
        assert!(!enriched[0].controllable);
    }
}
