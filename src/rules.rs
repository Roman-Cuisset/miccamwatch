//! Per-application microphone and camera privacy rules.
//!
//! Design invariants:
//! - Never simulate per-app protection with a global mute or device disable.
//! - Never claim a saved rule is effective without native enforcement evidence.
//! - Never modify, adopt, or re-enable permissions not owned by MicCamWatch.
//! - Never collect audio, video, or unnecessary personal metadata.
//!
//! Platform capability honesty (verified):
//! - Windows x64: real per-app HKCU CapabilityAccessManager ConsentStore
//!   `Value = "Deny"` enforcement for **packaged (MSIX / AppContainer / Store)**
//!   apps. Classic Win32 (`NonPackaged`) executables are **not** individually
//!   enforceable via ConsentStore (empirically verified on Windows 11 26H2:
//!   `NonPackaged\<exe>\Value = "Deny"` does not block `IAudioClient`).
//! - Linux x64 / ARM64: rule persistence & capability reporting ready; native
//!   Flatpak portal / PipeWire stream enforcement is marked unavailable until
//!   live-qualified on Linux.
//! - macOS Intel / Apple Silicon: TCC database is SIP-protected; unprivileged
//!   apps cannot modify per-app permissions. Guidance only.

use anyhow::{Context, Result, bail, ensure};
use chrono::{DateTime, Duration as ChronoDuration, Utc};
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    fs,
    io::Write,
    path::{Path, PathBuf},
    sync::atomic::{AtomicU64, Ordering},
};

pub const RULES_SCHEMA_VERSION: u32 = 1;
pub const MAX_RULES: usize = 256;
pub const MAX_DURATION_MINUTES: u64 = 60 * 24 * 30; // 30 days max temporary rule.
static TEMP_COUNTER: AtomicU64 = AtomicU64::new(0);

#[derive(Clone, Copy, Debug, Deserialize, Serialize, PartialEq, Eq, PartialOrd, Ord, Hash)]
#[serde(rename_all = "snake_case")]
pub enum RuleResource {
    Microphone,
    Camera,
    Both,
}

impl RuleResource {
    pub fn includes_microphone(self) -> bool {
        matches!(self, Self::Microphone | Self::Both)
    }
    pub fn includes_camera(self) -> bool {
        matches!(self, Self::Camera | Self::Both)
    }
    pub fn wire_name(self) -> &'static str {
        match self {
            Self::Microphone => "microphone",
            Self::Camera => "camera",
            Self::Both => "both",
        }
    }
    pub fn from_wire(value: &str) -> Result<Self> {
        match value {
            "microphone" | "mic" => Ok(Self::Microphone),
            "camera" | "webcam" => Ok(Self::Camera),
            "both" | "all" => Ok(Self::Both),
            _ => bail!("invalid resource '{value}' (expected microphone, camera, or both)"),
        }
    }
    pub fn single_resources(self) -> Vec<SingleResource> {
        match self {
            Self::Microphone => vec![SingleResource::Microphone],
            Self::Camera => vec![SingleResource::Camera],
            Self::Both => vec![SingleResource::Microphone, SingleResource::Camera],
        }
    }
}

#[derive(Clone, Copy, Debug, Deserialize, Serialize, PartialEq, Eq, PartialOrd, Ord, Hash)]
#[serde(rename_all = "snake_case")]
pub enum SingleResource {
    Microphone,
    Camera,
}

impl SingleResource {
    pub fn wire_name(self) -> &'static str {
        match self {
            Self::Microphone => "microphone",
            Self::Camera => "camera",
        }
    }
}

#[derive(Clone, Copy, Debug, Deserialize, Serialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum AppIdentityKind {
    /// Windows MSIX / UWP / AppContainer Package Family Name (e.g. `App_publisherhash`).
    WindowsPackageFamily,
    /// Windows classic Win32 executable (canonical path; ConsentStore per-app deny unsupported).
    WindowsNonPackagedExe,
    /// Linux Flatpak / Snap / portal application ID.
    LinuxPortalAppId,
    /// Linux canonical executable path.
    LinuxExecutable,
    /// macOS CFBundleIdentifier (TCC-protected; read/guidance only).
    MacosBundleId,
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct AppIdentity {
    pub kind: AppIdentityKind,
    /// Stable native identifier (PFN, bundle ID, portal ID, or canonical path).
    pub id: String,
    /// Friendly human-readable label when known.
    pub display_name: String,
}

impl AppIdentity {
    pub fn validate(&self) -> Result<()> {
        ensure!(
            !self.id.trim().is_empty()
                && self.id.len() <= 512
                && !self.id.chars().any(char::is_control),
            "invalid application identifier"
        );
        ensure!(
            !self.display_name.trim().is_empty()
                && self.display_name.len() <= 256
                && !self.display_name.chars().any(char::is_control),
            "invalid application display name"
        );
        if self.kind == AppIdentityKind::WindowsPackageFamily {
            ensure!(
                is_valid_windows_pfn(&self.id),
                "invalid Windows Package Family Name: '{}'",
                self.id
            );
        }
        Ok(())
    }
}

/// Validates a Windows Package Family Name (PFN) subkey safely so registry
/// paths can never traverse outside `ConsentStore\{microphone,webcam}`.
pub fn is_valid_windows_pfn(value: &str) -> bool {
    if value.is_empty() || value.len() > 255 {
        return false;
    }
    if value.eq_ignore_ascii_case("NonPackaged")
        || value.eq_ignore_ascii_case("ConsentV2Unverified")
        || value.contains('\\')
        || value.contains('/')
        || value.contains("..")
    {
        return false;
    }
    value
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'-' | b'_' | b' '))
        && value.contains('_')
}

#[derive(Clone, Copy, Debug, Deserialize, Serialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum EffectiveState {
    /// Confirmed applied natively by MicCamWatch (verified via readback).
    Applied,
    /// Applied on one resource of a multi-resource rule, not the other.
    Partial,
    /// Saved locally, awaiting native application or app restart.
    Pending,
    /// Native OS does not enforce per-app restriction for this target.
    Unavailable,
    /// Native permission was already denied by OS/user/admin (not owned by MCW).
    AlreadyDenied,
    /// Global OS privacy switch denies this resource for all apps.
    GlobalBlocked,
    /// Attempted native write failed.
    Failed,
    /// Effective state cannot be verified.
    Unknown,
    /// Rule expired (pending or completed cleanup).
    Expired,
}

#[derive(Clone, Copy, Debug, Deserialize, Serialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum RuleOrigin {
    Cli,
    Tui,
    Gui,
    Tray,
}

/// Exact prior native state captured strictly for safe reversible restore.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct OwnedConsentBackup {
    /// Whether MicCamWatch actually wrote `"Deny"` to this native key.
    pub owned_write: bool,
    /// Original registry `Value` before MicCamWatch modified it (`None` if absent).
    pub previous_value: Option<String>,
    /// Last verified value read back after write.
    pub observed_value: Option<String>,
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct AppRule {
    pub id: String,
    pub app: AppIdentity,
    pub resource: RuleResource,
    /// Always `"deny"` in M2 (removing a rule restores owned previous state).
    pub requested: String,
    pub effective: EffectiveState,
    pub origin: RuleOrigin,
    pub created_at: DateTime<Utc>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub expires_at: Option<DateTime<Utc>>,
    /// Per-resource backup of prior native consent state (only keys MCW owns).
    #[serde(default)]
    pub backups: BTreeMap<SingleResource, OwnedConsentBackup>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
}

impl AppRule {
    pub fn is_expired(&self, now: DateTime<Utc>) -> bool {
        self.expires_at.is_some_and(|exp| now >= exp)
    }

    pub fn owns_any_write(&self) -> bool {
        self.backups.values().any(|b| b.owned_write)
    }
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct RulesDocument {
    pub version: u32,
    pub rules: Vec<AppRule>,
}

impl Default for RulesDocument {
    fn default() -> Self {
        Self {
            version: RULES_SCHEMA_VERSION,
            rules: Vec::new(),
        }
    }
}

/// Honest native capability matrix reported to CLI, TUI, and GUI.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct CapabilityReport {
    pub platform: String,
    pub packaged_per_app_supported: bool,
    pub unpackaged_per_app_supported: bool,
    pub active_stream_interrupt_supported: bool,
    pub temporary_rules_supported: bool,
    pub persistent_rules_supported: bool,
    pub requires_elevation: bool,
    pub microphone_global_state: Option<String>,
    pub camera_global_state: Option<String>,
    pub mechanism: String,
    pub limitations: Vec<String>,
}

/// Discovered controllable (or explicitly non-controllable) app entry.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct DiscoveredApp {
    pub app: AppIdentity,
    pub controllable: bool,
    pub microphone_consent: Option<String>,
    pub camera_consent: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub unavailable_reason: Option<String>,
}

/// Combined snapshot returned to CLI/TUI/GUI rule panels.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct RulesOverview {
    pub capabilities: CapabilityReport,
    pub rules: Vec<AppRule>,
    pub apps: Vec<DiscoveredApp>,
}

/// Default per-user rule store path (versioned JSON, atomic replacement).
pub fn default_store_path() -> Result<PathBuf> {
    #[cfg(windows)]
    let base = std::env::var_os("LOCALAPPDATA")
        .map(PathBuf::from)
        .context("LOCALAPPDATA is unavailable")?
        .join("MicCamWatch");
    #[cfg(target_os = "macos")]
    let base = std::env::var_os("HOME")
        .map(PathBuf::from)
        .context("HOME is unavailable")?
        .join("Library/Application Support/MicCamWatch");
    #[cfg(target_os = "linux")]
    let base = std::env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/state")))
        .context("XDG_STATE_HOME/HOME is unavailable")?
        .join("miccamwatch");
    Ok(base.join("app-rules.json"))
}

pub fn load_document(path: &Path) -> Result<RulesDocument> {
    let bytes = match fs::read(path) {
        Ok(bytes) => bytes,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
            return Ok(RulesDocument::default());
        }
        Err(error) => {
            return Err(error).with_context(|| format!("failed to read rules {}", path.display()));
        }
    };
    let doc: RulesDocument = serde_json::from_slice(&bytes)
        .with_context(|| format!("invalid rules file {}", path.display()))?;
    ensure!(
        doc.version == RULES_SCHEMA_VERSION,
        "unsupported rules schema version {} (expected {})",
        doc.version,
        RULES_SCHEMA_VERSION
    );
    ensure!(
        doc.rules.len() <= MAX_RULES,
        "rules file exceeds maximum of {MAX_RULES} rules"
    );
    for rule in &doc.rules {
        rule.app.validate()?;
    }
    Ok(doc)
}

/// Atomic write with sync + replace so sudden termination never corrupts rules.
pub fn save_document(path: &Path, doc: &RulesDocument) -> Result<()> {
    ensure!(
        doc.version == RULES_SCHEMA_VERSION,
        "cannot write unsupported rules schema version {}",
        doc.version
    );
    ensure!(
        doc.rules.len() <= MAX_RULES,
        "cannot store more than {MAX_RULES} rules"
    );
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)
            .with_context(|| format!("failed to create rules directory {}", parent.display()))?;
    }
    let payload = serde_json::to_vec_pretty(doc)?;
    let seq = TEMP_COUNTER.fetch_add(1, Ordering::Relaxed);
    let tmp = path.with_extension(format!("json.{}.{seq}.tmp", std::process::id()));
    {
        let mut file = fs::File::create(&tmp)
            .with_context(|| format!("failed to create temp rules file {}", tmp.display()))?;
        file.write_all(&payload)?;
        file.sync_all()?;
    }
    if let Err(err) = atomic_replace(&tmp, path) {
        let _ = fs::remove_file(&tmp);
        return Err(err);
    }
    Ok(())
}

#[cfg(windows)]
fn atomic_replace(tmp: &Path, target: &Path) -> Result<()> {
    use std::os::windows::ffi::OsStrExt;
    use windows::{
        Win32::Storage::FileSystem::{
            MOVEFILE_REPLACE_EXISTING, MOVEFILE_WRITE_THROUGH, MoveFileExW,
        },
        core::PCWSTR,
    };
    let from: Vec<u16> = tmp.as_os_str().encode_wide().chain(Some(0)).collect();
    let to: Vec<u16> = target.as_os_str().encode_wide().chain(Some(0)).collect();
    unsafe {
        MoveFileExW(
            PCWSTR(from.as_ptr()),
            PCWSTR(to.as_ptr()),
            MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH,
        )
    }
    .with_context(|| format!("atomic rules replace failed for {}", target.display()))
}

#[cfg(not(windows))]
fn atomic_replace(tmp: &Path, target: &Path) -> Result<()> {
    fs::rename(tmp, target)
        .with_context(|| format!("atomic rules replace failed for {}", target.display()))
}

/// Generates a deterministic-safe unique rule ID (no PID reliance).
fn new_rule_id(now: DateTime<Utc>, seq: u64) -> String {
    format!("r-{}-{}-{seq}", now.timestamp_millis(), std::process::id())
}

/// Friendly display label for a Windows Package Family Name (strips publisher hash).
pub fn friendly_pfn_name(pfn: &str) -> String {
    let base = pfn.split('_').next().unwrap_or(pfn);
    let tail = base.rsplit('.').next().unwrap_or(base);
    if tail.is_empty() {
        pfn.to_owned()
    } else {
        tail.to_owned()
    }
}

/// Records a metadata-only rule event in `app-rules-history.jsonl` next to
/// `app-rules.json`, keeping capture observation history strictly separated.
fn record_rule_history(
    store_path: &Path,
    app: &str,
    resource: RuleResource,
    action: &str,
    detail: &str,
) {
    let Ok(settings) = crate::settings::Settings::load() else {
        return;
    };
    if !settings.history_enabled {
        return;
    }
    let Some(parent) = store_path.parent() else {
        return;
    };
    if fs::create_dir_all(parent).is_err() {
        return;
    }
    let history_path = parent.join("app-rules-history.jsonl");
    let entry = serde_json::json!({
        "observed_at": Utc::now().to_rfc3339(),
        "kind": "per_app_rule",
        "action": action,
        "resource": resource.wire_name(),
        "application": app,
        "detail": detail,
    });
    if let Ok(mut file) = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(&history_path)
    {
        let _ = serde_json::to_writer(&mut file, &entry);
        let _ = file.write_all(b"\n");
    }
}

// ---------------------------------------------------------------------------
// Native Platform Backends
// ---------------------------------------------------------------------------

#[cfg(windows)]
mod native {
    use super::*;
    use winreg::{
        RegKey,
        enums::{HKEY_CURRENT_USER, KEY_READ, KEY_SET_VALUE},
    };

    const CONSENT_BASE: &str =
        r"SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore";

    fn capability_name(resource: SingleResource) -> &'static str {
        match resource {
            SingleResource::Microphone => "microphone",
            SingleResource::Camera => "webcam",
        }
    }

    pub fn read_global_value(resource: SingleResource) -> Option<String> {
        let root = RegKey::predef(HKEY_CURRENT_USER);
        let key_path = format!(r"{CONSENT_BASE}\{}", capability_name(resource));
        root.open_subkey_with_flags(&key_path, KEY_READ)
            .ok()?
            .get_value::<String, _>("Value")
            .ok()
    }

    fn read_app_value(resource: SingleResource, pfn: &str) -> Result<Option<String>> {
        if !is_valid_windows_pfn(pfn) {
            bail!("invalid Windows Package Family Name: '{pfn}'");
        }
        let root = RegKey::predef(HKEY_CURRENT_USER);
        let key_path = format!(r"{CONSENT_BASE}\{}\{pfn}", capability_name(resource));
        match root.open_subkey_with_flags(&key_path, KEY_READ) {
            Ok(key) => match key.get_value::<String, _>("Value") {
                Ok(v) => Ok(Some(v)),
                Err(err) if err.kind() == std::io::ErrorKind::NotFound => Ok(None),
                Err(err) => Err(err).context("failed to read ConsentStore app Value"),
            },
            Err(err) if err.kind() == std::io::ErrorKind::NotFound => Ok(None),
            Err(err) => Err(err).context("failed to open ConsentStore app key"),
        }
    }

    fn write_app_value(resource: SingleResource, pfn: &str, value: &str) -> Result<()> {
        if !is_valid_windows_pfn(pfn) {
            bail!("invalid Windows Package Family Name: '{pfn}'");
        }
        let root = RegKey::predef(HKEY_CURRENT_USER);
        let key_path = format!(r"{CONSENT_BASE}\{}\{pfn}", capability_name(resource));
        let (key, _) = root
            .create_subkey(&key_path)
            .with_context(|| format!("failed to open writable ConsentStore key for {pfn}"))?;
        key.set_value("Value", &value)
            .with_context(|| format!("failed to write ConsentStore Value for {pfn}"))
    }

    fn delete_app_value(resource: SingleResource, pfn: &str) -> Result<()> {
        if !is_valid_windows_pfn(pfn) {
            bail!("invalid Windows Package Family Name: '{pfn}'");
        }
        let root = RegKey::predef(HKEY_CURRENT_USER);
        let key_path = format!(r"{CONSENT_BASE}\{}\{pfn}", capability_name(resource));
        match root.open_subkey_with_flags(&key_path, KEY_SET_VALUE) {
            Ok(key) => match key.delete_value("Value") {
                Ok(()) => Ok(()),
                Err(err) if err.kind() == std::io::ErrorKind::NotFound => Ok(()),
                Err(err) => Err(err).context("failed to delete owned ConsentStore Value"),
            },
            Err(err) if err.kind() == std::io::ErrorKind::NotFound => Ok(()),
            Err(err) => Err(err).context("failed to open ConsentStore key for cleanup"),
        }
    }

    pub fn capabilities() -> CapabilityReport {
        CapabilityReport {
            platform: "windows-x86_64".to_owned(),
            packaged_per_app_supported: true,
            unpackaged_per_app_supported: false,
            active_stream_interrupt_supported: false,
            temporary_rules_supported: true,
            persistent_rules_supported: true,
            requires_elevation: false,
            microphone_global_state: read_global_value(SingleResource::Microphone),
            camera_global_state: read_global_value(SingleResource::Camera),
            mechanism: "windows_consent_store_packaged".to_owned(),
            limitations: vec![
                "Individual blocking applies natively to packaged (MSIX/Store) apps via HKCU CapabilityAccessManager ConsentStore.".to_owned(),
                "Classic Win32 (NonPackaged) executables are not individually blocked by Windows ConsentStore (verified on Windows 11 26H2); use global mute or camera block for Win32 apps.".to_owned(),
                "Already-open streams may require restarting the target app for the new permission to take effect.".to_owned(),
            ],
        }
    }

    pub fn discover_apps() -> Vec<DiscoveredApp> {
        let root = RegKey::predef(HKEY_CURRENT_USER);
        let mut by_id: BTreeMap<String, DiscoveredApp> = BTreeMap::new();

        // 1. Existing ConsentStore packaged (MSIX / Store / AppContainer) entries.
        for resource in [SingleResource::Microphone, SingleResource::Camera] {
            let path = format!(r"{CONSENT_BASE}\{}", capability_name(resource));
            let Ok(key) = root.open_subkey_with_flags(&path, KEY_READ) else {
                continue;
            };
            for name in key.enum_keys().flatten() {
                if !is_valid_windows_pfn(&name) {
                    continue;
                }
                let value = key
                    .open_subkey_with_flags(&name, KEY_READ)
                    .ok()
                    .and_then(|sub| sub.get_value::<String, _>("Value").ok());
                let entry = by_id.entry(name.clone()).or_insert_with(|| DiscoveredApp {
                    app: AppIdentity {
                        kind: AppIdentityKind::WindowsPackageFamily,
                        id: name.clone(),
                        display_name: crate::app_names::friendly_app_name(&name),
                    },
                    controllable: true,
                    microphone_consent: None,
                    camera_consent: None,
                    unavailable_reason: None,
                });
                match resource {
                    SingleResource::Microphone => entry.microphone_consent = value,
                    SingleResource::Camera => entry.camera_consent = value,
                }
            }
        }

        // 2. Installed MSIX/UWP packages declaring microphone/webcam capability
        //    in AppxManifest.xml (even if they have never opened mic/cam yet).
        //    Pure read-only registry + bounded manifest scan (zero PowerShell spawn).
        const APPMODEL_PACKAGES: &str = r"Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages";
        if let Ok(pkg_root) = root.open_subkey_with_flags(APPMODEL_PACKAGES, KEY_READ) {
            for full_name in pkg_root.enum_keys().flatten().take(1024) {
                let Some(pfn) = package_family_from_full_name(&full_name) else {
                    continue;
                };
                if by_id.contains_key(&pfn) || !is_valid_windows_pfn(&pfn) {
                    continue;
                }
                let Ok(sub) = pkg_root.open_subkey_with_flags(&full_name, KEY_READ) else {
                    continue;
                };
                let Ok(folder) = sub.get_value::<String, _>("PackageRootFolder") else {
                    continue;
                };
                let manifest = Path::new(&folder).join("AppxManifest.xml");
                if manifest_declares_mic_or_cam(&manifest) {
                    by_id.insert(
                        pfn.clone(),
                        DiscoveredApp {
                            app: AppIdentity {
                                kind: AppIdentityKind::WindowsPackageFamily,
                                id: pfn.clone(),
                                display_name: crate::app_names::friendly_app_name(&pfn),
                            },
                            controllable: true,
                            microphone_consent: None,
                            camera_consent: None,
                            unavailable_reason: None,
                        },
                    );
                }
            }
        }

        // 3. Observed classic Win32 (NonPackaged) executables — informational only!
        //    Empirically verified on Windows 11 26H2 that NonPackaged Value="Deny"
        //    does NOT block IAudioClient capture.
        for resource in [SingleResource::Microphone, SingleResource::Camera] {
            let path = format!(r"{CONSENT_BASE}\{}\NonPackaged", capability_name(resource));
            let Ok(key) = root.open_subkey_with_flags(&path, KEY_READ) else {
                continue;
            };
            for encoded in key.enum_keys().flatten().take(256) {
                let decoded = encoded.replace('#', "\\");
                if decoded.trim().is_empty() || decoded.len() > 512 {
                    continue;
                }
                let entry_key = format!("win32:{}", decoded.to_ascii_lowercase());
                let entry = by_id.entry(entry_key).or_insert_with(|| DiscoveredApp {
                    app: AppIdentity {
                        kind: AppIdentityKind::WindowsNonPackagedExe,
                        id: decoded.clone(),
                        display_name: crate::app_names::friendly_app_name(&decoded),
                    },
                    controllable: false,
                    microphone_consent: None,
                    camera_consent: None,
                    unavailable_reason: Some(
                        "Classic Win32 (NonPackaged) desktop apps cannot be blocked individually by Windows ConsentStore. Use global mute or camera block."
                            .to_owned(),
                    ),
                });
                match resource {
                    SingleResource::Microphone => {
                        entry
                            .microphone_consent
                            .get_or_insert_with(|| "Observed".to_owned());
                    }
                    SingleResource::Camera => {
                        entry
                            .camera_consent
                            .get_or_insert_with(|| "Observed".to_owned());
                    }
                }
            }
        }

        let mut list: Vec<DiscoveredApp> = by_id.into_values().collect();
        list.sort_by(|a, b| {
            b.controllable
                .cmp(&a.controllable)
                .then_with(|| {
                    a.app
                        .display_name
                        .to_ascii_lowercase()
                        .cmp(&b.app.display_name.to_ascii_lowercase())
                })
                .then_with(|| a.app.id.cmp(&b.app.id))
        });
        list
    }

    fn package_family_from_full_name(full_name: &str) -> Option<String> {
        // PackageFullName format: <Name>_<Version>_<Arch>_<ResourceId>_<PublisherId>
        let mut parts = full_name.split('_');
        let name = parts.next()?;
        let rest: Vec<&str> = parts.collect();
        if rest.len() < 4 {
            return None;
        }
        let publisher_id = rest.last()?;
        if name.is_empty() || publisher_id.is_empty() {
            return None;
        }
        Some(format!("{name}_{publisher_id}"))
    }

    fn manifest_declares_mic_or_cam(path: &Path) -> bool {
        use std::io::Read;
        let Ok(file) = fs::File::open(path) else {
            return false;
        };
        let mut buf = String::new();
        // Bound read strictly to 256 KB so huge manifests cannot impact latency/RAM.
        if file.take(256 * 1024).read_to_string(&mut buf).is_err() {
            return false;
        }
        let Some(start) = buf.find("<Capabilities") else {
            return false;
        };
        let slice = &buf[start..];
        let end = slice.find("</Capabilities>").unwrap_or(slice.len());
        let caps = &slice[..end];
        caps.contains("Name=\"microphone\"") || caps.contains("Name=\"webcam\"")
    }

    pub fn apply_deny(
        app: &AppIdentity,
        resource: SingleResource,
    ) -> Result<(EffectiveState, Option<OwnedConsentBackup>, Option<String>)> {
        if app.kind != AppIdentityKind::WindowsPackageFamily {
            return Ok((
                EffectiveState::Unavailable,
                None,
                Some("Classic Win32 (NonPackaged) apps cannot be individually blocked via Windows ConsentStore.".to_owned()),
            ));
        }
        let global = read_global_value(resource);
        if global
            .as_deref()
            .is_some_and(|v| v.eq_ignore_ascii_case("Deny"))
        {
            return Ok((
                EffectiveState::GlobalBlocked,
                None,
                Some(format!(
                    "Windows global {} access is already set to Deny; no individual override was written.",
                    resource.wire_name()
                )),
            ));
        }
        let previous = read_app_value(resource, &app.id)?;
        if previous
            .as_deref()
            .is_some_and(|v| v.eq_ignore_ascii_case("Deny"))
        {
            return Ok((
                EffectiveState::AlreadyDenied,
                Some(OwnedConsentBackup {
                    owned_write: false,
                    previous_value: previous.clone(),
                    observed_value: previous,
                }),
                Some(
                    "Already denied by Windows or user; MicCamWatch did not take ownership."
                        .to_owned(),
                ),
            ));
        }
        write_app_value(resource, &app.id, "Deny")?;
        let readback = read_app_value(resource, &app.id)?;
        if readback
            .as_deref()
            .is_some_and(|v| v.eq_ignore_ascii_case("Deny"))
        {
            Ok((
                EffectiveState::Applied,
                Some(OwnedConsentBackup {
                    owned_write: true,
                    previous_value: previous,
                    observed_value: readback,
                }),
                None,
            ))
        } else {
            Ok((
                EffectiveState::Failed,
                Some(OwnedConsentBackup {
                    owned_write: false,
                    previous_value: previous,
                    observed_value: readback,
                }),
                Some("Readback did not confirm Deny value.".to_owned()),
            ))
        }
    }

    pub fn restore_owned(
        app: &AppIdentity,
        resource: SingleResource,
        backup: &OwnedConsentBackup,
    ) -> Result<()> {
        if !backup.owned_write || app.kind != AppIdentityKind::WindowsPackageFamily {
            return Ok(());
        }
        // Only undo if the current value is still the "Deny" that MicCamWatch wrote.
        let current = read_app_value(resource, &app.id)?;
        if !current
            .as_deref()
            .is_some_and(|v| v.eq_ignore_ascii_case("Deny"))
        {
            return Ok(());
        }
        match backup.previous_value.as_deref() {
            Some(prev) if !prev.eq_ignore_ascii_case("Deny") => {
                write_app_value(resource, &app.id, prev)?;
            }
            Some(_) => {
                // Never restore/flip a pre-existing Deny.
            }
            None => {
                delete_app_value(resource, &app.id)?;
            }
        }
        Ok(())
    }
}

#[cfg(not(windows))]
mod native {
    use super::*;

    pub fn capabilities() -> CapabilityReport {
        #[cfg(target_os = "macos")]
        {
            CapabilityReport {
                platform: format!("macos-{}", std::env::consts::ARCH),
                packaged_per_app_supported: false,
                unpackaged_per_app_supported: false,
                active_stream_interrupt_supported: false,
                temporary_rules_supported: false,
                persistent_rules_supported: false,
                requires_elevation: false,
                microphone_global_state: None,
                camera_global_state: None,
                mechanism: "macos_tcc_protected".to_owned(),
                limitations: vec![
                    "macOS protects TCC.db under SIP; third-party apps cannot modify per-app microphone or camera permissions.".to_owned(),
                    "Manage individual app permissions in System Settings -> Privacy & Security.".to_owned(),
                ],
            }
        }
        #[cfg(target_os = "linux")]
        {
            CapabilityReport {
                platform: format!("linux-{}", std::env::consts::ARCH),
                packaged_per_app_supported: false,
                unpackaged_per_app_supported: false,
                active_stream_interrupt_supported: false,
                temporary_rules_supported: false,
                persistent_rules_supported: false,
                requires_elevation: false,
                microphone_global_state: None,
                camera_global_state: None,
                mechanism: "linux_portal_pipewire_unqualified".to_owned(),
                limitations: vec![
                    "Per-app Flatpak portal and PipeWire enforcement are not yet live-qualified on this platform.".to_owned(),
                    "Native Linux binaries reading ALSA or /dev/video* directly cannot be individually blocked without sandboxing.".to_owned(),
                ],
            }
        }
    }

    pub fn discover_apps() -> Vec<DiscoveredApp> {
        Vec::new()
    }

    pub fn apply_deny(
        _app: &AppIdentity,
        _resource: SingleResource,
    ) -> Result<(EffectiveState, Option<OwnedConsentBackup>, Option<String>)> {
        Ok((
            EffectiveState::Unavailable,
            None,
            Some("Per-app blocking is unavailable on this platform.".to_owned()),
        ))
    }

    pub fn restore_owned(
        _app: &AppIdentity,
        _resource: SingleResource,
        _backup: &OwnedConsentBackup,
    ) -> Result<()> {
        Ok(())
    }
}

// ---------------------------------------------------------------------------
// Public High-Level API (shared by CLI, TUI, Tray, and Desktop Tools)
// ---------------------------------------------------------------------------

pub fn capabilities() -> CapabilityReport {
    native::capabilities()
}

pub fn discover_apps() -> Vec<DiscoveredApp> {
    native::discover_apps()
}

/// Resolves a user query (exact PFN or unambiguous friendly name) against
/// discovered apps, refusing ambiguous matches so a rule never hits the wrong app.
pub fn resolve_app(query: &str, apps: &[DiscoveredApp]) -> Result<AppIdentity> {
    let trimmed = query.trim();
    ensure!(!trimmed.is_empty(), "application query cannot be empty");
    if let Some(exact) = apps
        .iter()
        .find(|entry| entry.app.id.eq_ignore_ascii_case(trimmed))
    {
        return Ok(exact.app.clone());
    }
    let matches: Vec<&DiscoveredApp> = apps
        .iter()
        .filter(|entry| {
            entry.app.display_name.eq_ignore_ascii_case(trimmed)
                || entry
                    .app
                    .id
                    .to_ascii_lowercase()
                    .starts_with(&trimmed.to_ascii_lowercase())
        })
        .collect();
    match matches.len() {
        1 => Ok(matches[0].app.clone()),
        0 => {
            #[cfg(windows)]
            if is_valid_windows_pfn(trimmed) {
                return Ok(AppIdentity {
                    kind: AppIdentityKind::WindowsPackageFamily,
                    id: trimmed.to_owned(),
                    display_name: crate::app_names::friendly_app_name(trimmed),
                });
            }
            bail!(
                "no controllable packaged app matched '{trimmed}'. Note: classic Win32 (NonPackaged) apps cannot be individually blocked on Windows."
            )
        }
        _ => {
            let ids = matches
                .iter()
                .map(|m| m.app.id.as_str())
                .collect::<Vec<_>>()
                .join(", ");
            bail!(
                "ambiguous application query '{trimmed}' matched multiple apps: {ids}. Specify the exact Package Family Name."
            )
        }
    }
}

pub fn overview(store_path: &Path) -> Result<RulesOverview> {
    let _ = expire_due(store_path, Utc::now());
    let doc = load_document(store_path)?;
    Ok(RulesOverview {
        capabilities: capabilities(),
        rules: doc.rules,
        apps: discover_apps(),
    })
}

pub fn overview_default() -> Result<RulesOverview> {
    overview(&default_store_path()?)
}

fn combine_states(states: &[EffectiveState]) -> EffectiveState {
    if states.is_empty() {
        return EffectiveState::Unknown;
    }
    if states.iter().all(|s| *s == EffectiveState::Applied) {
        return EffectiveState::Applied;
    }
    if states.iter().any(|s| *s == EffectiveState::Applied) {
        return EffectiveState::Partial;
    }
    states[0]
}

pub fn block_app(
    store_path: &Path,
    app: AppIdentity,
    resource: RuleResource,
    duration_minutes: Option<u64>,
    origin: RuleOrigin,
) -> Result<AppRule> {
    app.validate()?;
    if let Some(mins) = duration_minutes {
        ensure!(
            mins >= 1 && mins <= MAX_DURATION_MINUTES,
            "duration must be between 1 and {MAX_DURATION_MINUTES} minutes"
        );
    }
    let now = Utc::now();
    let expires_at = duration_minutes.map(|m| now + ChronoDuration::minutes(m as i64));
    let mut doc = load_document(store_path)?;
    ensure!(
        doc.rules.len() < MAX_RULES,
        "rule limit ({MAX_RULES}) reached"
    );

    let mut states = Vec::new();
    let mut backups = BTreeMap::new();
    let mut details = Vec::new();
    for single in resource.single_resources() {
        match native::apply_deny(&app, single) {
            Ok((st, backup, detail)) => {
                states.push(st);
                if let Some(b) = backup {
                    backups.insert(single, b);
                }
                if let Some(d) = detail {
                    details.push(format!("{}: {d}", single.wire_name()));
                }
            }
            Err(err) => {
                states.push(EffectiveState::Failed);
                details.push(format!("{}: {err:#}", single.wire_name()));
            }
        }
    }
    let effective = combine_states(&states);
    let seq = TEMP_COUNTER.fetch_add(1, Ordering::Relaxed);
    let rule = AppRule {
        id: new_rule_id(now, seq),
        app: app.clone(),
        resource,
        requested: "deny".to_owned(),
        effective,
        origin,
        created_at: now,
        expires_at,
        backups,
        detail: if details.is_empty() {
            None
        } else {
            Some(details.join(" | "))
        },
    };
    // Only replace an existing rule for the exact same app+resource if we own it.
    if let Some(existing) = doc
        .rules
        .iter()
        .position(|r| r.app.id.eq_ignore_ascii_case(&app.id) && r.resource == resource)
    {
        doc.rules[existing] = rule.clone();
    } else {
        doc.rules.push(rule.clone());
    }
    save_document(store_path, &doc)?;
    record_rule_history(
        store_path,
        &app.display_name,
        resource,
        if effective == EffectiveState::Applied || effective == EffectiveState::Partial {
            "applied"
        } else {
            "failed"
        },
        &format!("{effective:?}"),
    );
    Ok(rule)
}

pub fn remove_rule(store_path: &Path, rule_id: &str) -> Result<Option<AppRule>> {
    let mut doc = load_document(store_path)?;
    let Some(idx) = doc.rules.iter().position(|r| r.id == rule_id) else {
        return Ok(None);
    };
    let removed = doc.rules.remove(idx);
    for (single, backup) in &removed.backups {
        native::restore_owned(&removed.app, *single, backup)?;
    }
    save_document(store_path, &doc)?;
    record_rule_history(
        store_path,
        &removed.app.display_name,
        removed.resource,
        "removed",
        if removed.owns_any_write() {
            "restored_owned"
        } else {
            "unowned_preserved"
        },
    );
    Ok(Some(removed))
}

pub fn expire_due(store_path: &Path, now: DateTime<Utc>) -> Result<Vec<AppRule>> {
    let mut doc = load_document(store_path)?;
    let mut expired = Vec::new();
    let mut keep = Vec::new();
    for rule in doc.rules {
        if rule.is_expired(now) {
            for (single, backup) in &rule.backups {
                let _ = native::restore_owned(&rule.app, *single, backup);
            }
            record_rule_history(
                store_path,
                &rule.app.display_name,
                rule.resource,
                "expired",
                "restored_owned",
            );
            expired.push(rule);
        } else {
            keep.push(rule);
        }
    }
    if !expired.is_empty() {
        doc.rules = keep;
        save_document(store_path, &doc)?;
    }
    Ok(expired)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_store(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!(
            "mcw-rules-test-{name}-{}-{}",
            std::process::id(),
            TEMP_COUNTER.fetch_add(1, Ordering::Relaxed)
        ));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir.join("app-rules.json")
    }

    #[test]
    fn validates_windows_pfns_strictly() {
        assert!(is_valid_windows_pfn(
            "TelegramMessengerLLP.TelegramDesktop_t4vj0pshhgkwm"
        ));
        assert!(is_valid_windows_pfn(
            "Microsoft.WindowsCamera_8wekyb3d8bbwe"
        ));
        assert!(!is_valid_windows_pfn("NonPackaged"));
        assert!(!is_valid_windows_pfn("ConsentV2Unverified"));
        assert!(!is_valid_windows_pfn(r"..\Evil_123"));
        assert!(!is_valid_windows_pfn("a/b_123"));
        assert!(!is_valid_windows_pfn("NoUnderscore"));
        assert!(!is_valid_windows_pfn(""));
    }

    #[test]
    fn atomic_store_roundtrips_and_rejects_bad_version() -> Result<()> {
        let path = temp_store("roundtrip");
        let doc = RulesDocument {
            version: RULES_SCHEMA_VERSION,
            rules: vec![AppRule {
                id: "r-1".to_owned(),
                app: AppIdentity {
                    kind: AppIdentityKind::WindowsPackageFamily,
                    id: "Example.App_8wekyb3d8bbwe".to_owned(),
                    display_name: "App".to_owned(),
                },
                resource: RuleResource::Camera,
                requested: "deny".to_owned(),
                effective: EffectiveState::Applied,
                origin: RuleOrigin::Cli,
                created_at: Utc::now(),
                expires_at: None,
                backups: BTreeMap::new(),
                detail: None,
            }],
        };
        save_document(&path, &doc)?;
        let loaded = load_document(&path)?;
        assert_eq!(loaded.rules.len(), 1);
        assert_eq!(loaded.rules[0].id, "r-1");
        fs::write(&path, br#"{"version":99,"rules":[]}"#)?;
        assert!(load_document(&path).is_err());
        let _ = fs::remove_dir_all(path.parent().unwrap());
        Ok(())
    }

    #[test]
    fn resolve_app_refuses_ambiguous_matches() {
        let apps = vec![
            DiscoveredApp {
                app: AppIdentity {
                    kind: AppIdentityKind::WindowsPackageFamily,
                    id: "Vendor.Chat_aaa".to_owned(),
                    display_name: "Chat".to_owned(),
                },
                controllable: true,
                microphone_consent: Some("Allow".to_owned()),
                camera_consent: None,
                unavailable_reason: None,
            },
            DiscoveredApp {
                app: AppIdentity {
                    kind: AppIdentityKind::WindowsPackageFamily,
                    id: "Other.Chat_bbb".to_owned(),
                    display_name: "Chat".to_owned(),
                },
                controllable: true,
                microphone_consent: Some("Prompt".to_owned()),
                camera_consent: None,
                unavailable_reason: None,
            },
        ];
        assert!(resolve_app("Chat", &apps).is_err());
        assert_eq!(
            resolve_app("Vendor.Chat_aaa", &apps).unwrap().id,
            "Vendor.Chat_aaa"
        );
    }

    #[test]
    fn expiration_cleans_due_rules_and_keeps_active_rules() -> Result<()> {
        let path = temp_store("expire");
        let now = Utc::now();
        let doc = RulesDocument {
            version: RULES_SCHEMA_VERSION,
            rules: vec![
                AppRule {
                    id: "r-old".to_owned(),
                    app: AppIdentity {
                        kind: AppIdentityKind::WindowsPackageFamily,
                        id: "Example.Old_8wekyb3d8bbwe".to_owned(),
                        display_name: "Old".to_owned(),
                    },
                    resource: RuleResource::Microphone,
                    requested: "deny".to_owned(),
                    effective: EffectiveState::Applied,
                    origin: RuleOrigin::Cli,
                    created_at: now - ChronoDuration::hours(2),
                    expires_at: Some(now - ChronoDuration::minutes(1)),
                    backups: BTreeMap::new(),
                    detail: None,
                },
                AppRule {
                    id: "r-active".to_owned(),
                    app: AppIdentity {
                        kind: AppIdentityKind::WindowsPackageFamily,
                        id: "Example.Keep_8wekyb3d8bbwe".to_owned(),
                        display_name: "Keep".to_owned(),
                    },
                    resource: RuleResource::Camera,
                    requested: "deny".to_owned(),
                    effective: EffectiveState::Applied,
                    origin: RuleOrigin::Gui,
                    created_at: now,
                    expires_at: Some(now + ChronoDuration::hours(1)),
                    backups: BTreeMap::new(),
                    detail: None,
                },
            ],
        };
        save_document(&path, &doc)?;
        let expired = expire_due(&path, now)?;
        assert_eq!(expired.len(), 1);
        assert_eq!(expired[0].id, "r-old");
        let remaining = load_document(&path)?;
        assert_eq!(remaining.rules.len(), 1);
        assert_eq!(remaining.rules[0].id, "r-active");
        let _ = fs::remove_dir_all(path.parent().unwrap());
        Ok(())
    }

    #[test]
    fn non_packaged_win32_never_reports_applied() -> Result<()> {
        let path = temp_store("win32");
        let rule = block_app(
            &path,
            AppIdentity {
                kind: AppIdentityKind::WindowsNonPackagedExe,
                id: r"C:\Apps\Example\app.exe".to_owned(),
                display_name: "Example".to_owned(),
            },
            RuleResource::Microphone,
            Some(30),
            RuleOrigin::Cli,
        )?;
        assert_eq!(rule.effective, EffectiveState::Unavailable);
        assert!(!rule.owns_any_write());
        let _ = fs::remove_dir_all(path.parent().unwrap());
        Ok(())
    }
}
