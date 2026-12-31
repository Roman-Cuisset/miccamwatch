//! Coordinated manual privacy lock ownership and safe restoration.
//!
//! Design invariants:
//! - Never presents software microphone mute as an OS access denial.
//! - Never reports `applied` when only a subset of resources succeeded (`partial`).
//! - Tracks pre-existing protections and only restores changes owned by manual lock.
//! - Never disables a protection still required by session-lock policy or pre-existing state.
//! - Uses a monotonic generation counter + file lock to guard concurrent toggles.
//! - Persists atomically in `manual-privacy-lock.json` so engine restarts reconcile honestly.

use crate::model::MicrophoneMuteState;
use anyhow::{Context, Result, ensure};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
#[cfg(windows)]
use std::os::windows::ffi::OsStrExt;
use std::{
    fs,
    io::Write,
    path::{Path, PathBuf},
    sync::atomic::{AtomicU64, Ordering},
};
#[cfg(windows)]
use windows::{
    Win32::Storage::FileSystem::{MOVEFILE_REPLACE_EXISTING, MOVEFILE_WRITE_THROUGH, MoveFileExW},
    core::PCWSTR,
};

pub const MANUAL_LOCK_SCHEMA_VERSION: u32 = 1;
static TEMP_COUNTER: AtomicU64 = AtomicU64::new(0);

#[derive(Clone, Copy, Debug, Default, Deserialize, Serialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum ManualLockState {
    #[default]
    Inactive,
    Requested,
    Applied,
    Partial,
    Unavailable,
    Unknown,
    Failed,
}

impl ManualLockState {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Inactive => "inactive",
            Self::Requested => "requested",
            Self::Applied => "applied",
            Self::Partial => "partial",
            Self::Unavailable => "unavailable",
            Self::Unknown => "unknown",
            Self::Failed => "failed",
        }
    }
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
#[serde(default)]
pub struct ManualLockRecord {
    pub version: u32,
    pub active: bool,
    pub generation: u64,
    pub activated_at: Option<DateTime<Utc>>,
    pub origin: Option<String>,
    /// `Some(true)` = already muted before manual lock (do not unmute on disable).
    /// `None` = unknown prior state (keep safe state on disable).
    pub mic_preexisting_muted: Option<bool>,
    pub mic_owned_by_manual: bool,
    /// `Some(true)` = already blocked before manual lock (do not allow on disable).
    /// `None` = unknown prior state (keep safe state on disable).
    pub cam_preexisting_blocked: Option<bool>,
    pub cam_owned_by_manual: bool,
    pub last_state: ManualLockState,
    pub last_detail: Option<String>,
}

impl Default for ManualLockRecord {
    fn default() -> Self {
        Self {
            version: MANUAL_LOCK_SCHEMA_VERSION,
            active: false,
            generation: 0,
            activated_at: None,
            origin: None,
            mic_preexisting_muted: None,
            mic_owned_by_manual: false,
            cam_preexisting_blocked: None,
            cam_owned_by_manual: false,
            last_state: ManualLockState::Inactive,
            last_detail: None,
        }
    }
}

/// Complete observed + ownership report for CLI, GUI, tray, and TUI.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct ManualLockReport {
    pub active: bool,
    pub generation: u64,
    pub effective: ManualLockState,
    pub microphone_mute_state: String,
    pub microphone_scope: &'static str,
    pub microphone_protected: bool,
    pub microphone_owned_by_manual: bool,
    pub microphone_preexisting: Option<bool>,
    pub camera_state: String,
    pub camera_requested: Option<bool>,
    pub camera_service_active: Option<bool>,
    pub camera_protected: bool,
    pub camera_owned_by_manual: bool,
    pub camera_preexisting: Option<bool>,
    pub camera_needs_reactivation: bool,
    pub session_lock_policy: SessionLockPolicySnapshot,
    pub restored_microphone: bool,
    pub restored_camera: bool,
    pub notes: Vec<String>,
    pub activated_at: Option<DateTime<Utc>>,
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
pub struct SessionLockPolicySnapshot {
    pub mute_on_lock: bool,
    pub block_camera_on_lock: bool,
    pub restore_on_unlock: bool,
}

pub fn record_path() -> Result<PathBuf> {
    Ok(crate::settings::data_dir()?.join("manual-privacy-lock.json"))
}

pub fn load_record_at(path: &Path) -> Result<ManualLockRecord> {
    let bytes = match fs::read(path) {
        Ok(bytes) => bytes,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
            return Ok(ManualLockRecord::default());
        }
        Err(error) => {
            return Err(error).with_context(|| format!("failed to read {}", path.display()));
        }
    };
    ensure!(
        bytes.len() <= 64 * 1024,
        "manual lock record exceeds 64 KiB"
    );
    let record: ManualLockRecord =
        serde_json::from_slice(&bytes).with_context(|| format!("invalid {}", path.display()))?;
    ensure!(
        record.version == MANUAL_LOCK_SCHEMA_VERSION,
        "unsupported manual lock record version {}",
        record.version
    );
    Ok(record)
}

pub fn save_record_at(path: &Path, record: &ManualLockRecord) -> Result<()> {
    let parent = path.parent().context("manual lock path has no parent")?;
    fs::create_dir_all(parent)?;
    let payload = serde_json::to_vec_pretty(record)?;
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

pub fn update_record_at(
    path: &Path,
    change: impl FnOnce(&mut ManualLockRecord) -> Result<()>,
) -> Result<ManualLockRecord> {
    let parent = path.parent().context("manual lock path has no parent")?;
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
        .context("cannot open manual lock file lock")?;
    lock.lock().context("cannot lock manual lock record")?;
    let mut record = load_record_at(path)?;
    change(&mut record)?;
    save_record_at(path, &record)?;
    Ok(record)
}

/// Derive the honest coordinated state from observed per-resource states.
/// Never claims `Applied` unless BOTH microphone and camera are confirmed protected.
pub fn derive_coordinated_state(
    active: bool,
    mic_protected: Option<bool>,
    cam_protected: Option<bool>,
    camera_needs_reactivation: bool,
    any_error: bool,
) -> ManualLockState {
    if !active {
        return ManualLockState::Inactive;
    }
    if any_error {
        return match (mic_protected, cam_protected) {
            (Some(true), _) | (_, Some(true)) => ManualLockState::Partial,
            _ => ManualLockState::Failed,
        };
    }
    if camera_needs_reactivation {
        return match mic_protected {
            Some(true) => ManualLockState::Partial,
            _ => ManualLockState::Requested,
        };
    }
    match (mic_protected, cam_protected) {
        (Some(true), Some(true)) => ManualLockState::Applied,
        (Some(true), Some(false)) | (Some(false), Some(true)) => ManualLockState::Partial,
        (Some(true), None) | (None, Some(true)) => ManualLockState::Partial,
        (None, None) => ManualLockState::Unknown,
        (Some(false), None) | (None, Some(false)) => ManualLockState::Partial,
        (Some(false), Some(false)) => ManualLockState::Failed,
    }
}

/// Compute safe restoration decisions when disabling manual lock.
/// Returns `(should_restore_mic, should_restore_cam, notes)`.
pub fn restoration_plan(
    record: &ManualLockRecord,
    session_locked: bool,
    mute_on_lock: bool,
    block_camera_on_lock: bool,
) -> (bool, bool, Vec<String>) {
    let mut notes = Vec::new();
    let restore_mic = if !record.mic_owned_by_manual {
        if record.mic_preexisting_muted == Some(true) {
            notes.push("Microphone was already muted before manual lock; preserved.".to_owned());
        } else if record.mic_preexisting_muted.is_none() {
            notes.push("Prior microphone state was unknown; safe state preserved.".to_owned());
        }
        false
    } else if session_locked && mute_on_lock {
        notes.push("Microphone remains muted because session-lock policy is active.".to_owned());
        false
    } else {
        true
    };

    let restore_cam = if !record.cam_owned_by_manual {
        if record.cam_preexisting_blocked == Some(true) {
            notes.push("Camera was already blocked before manual lock; preserved.".to_owned());
        } else if record.cam_preexisting_blocked.is_none() {
            notes.push("Prior camera state was unknown; safe state preserved.".to_owned());
        }
        false
    } else if session_locked && block_camera_on_lock {
        notes.push("Camera remains blocked because session-lock policy is active.".to_owned());
        false
    } else {
        true
    };

    (restore_mic, restore_cam, notes)
}

/// Observe current manual lock state without executing any privileged action or helper.
pub fn observe_status(
    record: &ManualLockRecord,
    mic_state: Result<MicrophoneMuteState, String>,
    cam_state: &str,
    cam_requested: Option<bool>,
    cam_service_active: Option<bool>,
    settings: &crate::settings::Settings,
) -> ManualLockReport {
    let mut notes = Vec::new();
    let (mic_label, mic_protected) = match mic_state {
        Ok(MicrophoneMuteState::Muted) => ("muted".to_owned(), Some(true)),
        Ok(MicrophoneMuteState::Unmuted) => ("unmuted".to_owned(), Some(false)),
        Ok(MicrophoneMuteState::Mixed) => ("mixed".to_owned(), Some(false)),
        Ok(MicrophoneMuteState::Unavailable) => ("unavailable".to_owned(), None),
        Err(err) => {
            notes.push(format!("Microphone status unavailable: {err}"));
            ("unknown".to_owned(), None)
        }
    };
    let camera_needs_reactivation =
        cam_requested == Some(true) && cam_service_active == Some(false);
    let cam_protected = match cam_state {
        "blocked" | "owned" if cam_service_active != Some(false) => Some(true),
        "allowed" | "absent" => Some(false),
        "system_managed" => Some(true),
        "blocked" | "owned" => Some(false),
        _ => None,
    };
    if camera_needs_reactivation {
        notes.push(
            "Camera protection was requested, but the Windows elevated helper is inactive; explicit reactivation is required."
                .to_owned(),
        );
    }
    let effective = derive_coordinated_state(
        record.active,
        mic_protected,
        cam_protected,
        camera_needs_reactivation,
        false,
    );
    if record.active && effective == ManualLockState::Partial {
        notes.push(
            "Partial protection only: not all supported devices are confirmed protected."
                .to_owned(),
        );
    }
    notes.push(
        "Software microphone mute is NOT an OS access denial; exclusive capture may bypass mute."
            .to_owned(),
    );
    ManualLockReport {
        active: record.active,
        generation: record.generation,
        effective,
        microphone_mute_state: mic_label,
        microphone_scope: "software_mute_not_access_denial",
        microphone_protected: mic_protected == Some(true),
        microphone_owned_by_manual: record.mic_owned_by_manual,
        microphone_preexisting: record.mic_preexisting_muted,
        camera_state: cam_state.to_owned(),
        camera_requested: cam_requested,
        camera_service_active: cam_service_active,
        camera_protected: cam_protected == Some(true),
        camera_owned_by_manual: record.cam_owned_by_manual,
        camera_preexisting: record.cam_preexisting_blocked,
        camera_needs_reactivation,
        session_lock_policy: SessionLockPolicySnapshot {
            mute_on_lock: settings.mute_on_lock,
            block_camera_on_lock: settings.block_camera_on_lock,
            restore_on_unlock: settings.restore_on_unlock,
        },
        restored_microphone: false,
        restored_camera: false,
        notes,
        activated_at: record.activated_at,
    }
}

/// Query current live manual lock status from the host (read-only, zero prompts).
pub fn status(
    policy: &crate::config::Policy,
    settings: &crate::settings::Settings,
) -> Result<ManualLockReport> {
    let record = record_path()
        .and_then(|p| load_record_at(&p))
        .unwrap_or_default();
    let mic_state = crate::platform::PlatformMonitor::new(policy.clone())
        .and_then(|m| m.microphone_mute_state())
        .map_err(|e| format!("{e:#}"));
    #[cfg(windows)]
    let (cam_state, cam_req, cam_svc) = match crate::privacy::camera_observation() {
        Ok(obs) => (
            obs.state.as_str().to_owned(),
            Some(obs.desired_blocked),
            Some(obs.helper_active),
        ),
        Err(_) => ("unknown".to_owned(), None, None),
    };
    #[cfg(not(windows))]
    let (cam_state, cam_req, cam_svc) = match crate::privacy::camera_state() {
        Ok(state) => (state.as_str().to_owned(), None, None),
        Err(_) => ("unknown".to_owned(), None, None),
    };
    Ok(observe_status(
        &record, mic_state, &cam_state, cam_req, cam_svc, settings,
    ))
}

/// Shared execution path for manual coordinated privacy lock (CLI, tray, GUI IPC).
/// Never duplicates protection logic or claims `Applied` when only a subset succeeded.
pub fn execute(
    policy: &crate::config::Policy,
    settings: &crate::settings::Settings,
    enable: bool,
    expected_generation: Option<u64>,
    origin: &str,
    camera_action: Option<&dyn Fn(bool) -> Result<()>>,
) -> Result<ManualLockReport> {
    let path = record_path()?;
    let current = load_record_at(&path).unwrap_or_default();
    if let Some(expected) = expected_generation {
        ensure!(
            current.generation == expected,
            "Manual privacy lock state changed concurrently; refresh and retry"
        );
    }
    let monitor = crate::platform::PlatformMonitor::new(policy.clone())?;
    let mic_before = monitor.microphone_mute_state().ok();
    let mic_pre_muted = mic_before.and_then(|s| match s {
        MicrophoneMuteState::Muted => Some(true),
        MicrophoneMuteState::Unmuted => Some(false),
        MicrophoneMuteState::Mixed | MicrophoneMuteState::Unavailable => None,
    });

    #[cfg(windows)]
    let cam_pre_blocked = crate::privacy::camera_observation()
        .ok()
        .map(|o| o.desired_blocked);
    #[cfg(not(windows))]
    let cam_pre_blocked = crate::privacy::camera_state()
        .ok()
        .map(|s| s == crate::privacy::CameraPrivacyState::Blocked);

    let mut extra_notes: Vec<String> = Vec::new();
    let mut restored_mic = false;
    let mut restored_cam = false;
    let mut any_error = false;

    if enable {
        let mut mic_owned = current.mic_owned_by_manual;
        if mic_pre_muted == Some(false) || (mic_pre_muted.is_none() && !current.active) {
            match monitor.set_microphone_mute(true) {
                Ok(_) => mic_owned = true,
                Err(err) => {
                    any_error = true;
                    extra_notes.push(format!("Microphone mute failed: {err:#}"));
                }
            }
        }

        let mut cam_owned = current.cam_owned_by_manual;
        if cam_pre_blocked != Some(true) {
            #[cfg(windows)]
            {
                if let Some(apply_cam) = camera_action {
                    match apply_cam(true) {
                        Ok(()) => cam_owned = true,
                        Err(err) => {
                            any_error = true;
                            extra_notes.push(format!(
                                "Camera block was not completed (UAC may be required or declined): {err:#}"
                            ));
                        }
                    }
                } else {
                    extra_notes.push(
                        "Camera block requires the running tray coordinator and explicit Windows UAC approval; not launched implicitly."
                            .to_owned(),
                    );
                }
            }
            #[cfg(not(windows))]
            {
                let result = match camera_action {
                    Some(apply_cam) => apply_cam(true),
                    None => crate::privacy::set_camera_state(
                        crate::privacy::CameraPrivacyState::Blocked,
                    ),
                };
                match result {
                    Ok(()) => cam_owned = true,
                    Err(err) => {
                        any_error = true;
                        extra_notes.push(format!("Camera block unavailable or refused: {err:#}"));
                    }
                }
            }
        }

        let updated = update_record_at(&path, |rec| {
            if let Some(expected) = expected_generation {
                ensure!(
                    rec.generation == expected,
                    "Manual privacy lock changed concurrently"
                );
            }
            rec.active = true;
            rec.generation = rec.generation.saturating_add(1);
            rec.activated_at = Some(Utc::now());
            rec.origin = Some(origin.to_owned());
            if !current.active {
                rec.mic_preexisting_muted = mic_pre_muted;
                rec.cam_preexisting_blocked = cam_pre_blocked;
            }
            rec.mic_owned_by_manual = mic_owned;
            rec.cam_owned_by_manual = cam_owned;
            Ok(())
        })?;
        let mut report = status(policy, settings)?;
        if any_error && report.effective == ManualLockState::Applied {
            report.effective = ManualLockState::Partial;
        }
        report.notes.extend(extra_notes);
        let _ = update_record_at(&path, |rec| {
            if rec.generation == updated.generation {
                rec.last_state = report.effective;
                rec.last_detail = report.notes.first().cloned();
            }
            Ok(())
        });
        Ok(report)
    } else {
        let (should_restore_mic, should_restore_cam, plan_notes) = restoration_plan(
            &current,
            false,
            settings.mute_on_lock,
            settings.block_camera_on_lock,
        );
        extra_notes.extend(plan_notes);

        if should_restore_mic {
            match monitor.set_microphone_mute(false) {
                Ok(_) => restored_mic = true,
                Err(err) => {
                    any_error = true;
                    extra_notes.push(format!("Microphone restore failed: {err:#}"));
                }
            }
        }
        if should_restore_cam {
            #[cfg(windows)]
            {
                if let Some(apply_cam) = camera_action {
                    match apply_cam(false) {
                        Ok(()) => restored_cam = true,
                        Err(err) => {
                            any_error = true;
                            extra_notes.push(format!("Camera restore failed: {err:#}"));
                        }
                    }
                } else {
                    extra_notes.push(
                        "Camera restoration requires the running tray coordinator; camera state was left safe."
                            .to_owned(),
                    );
                }
            }
            #[cfg(not(windows))]
            {
                let result = match camera_action {
                    Some(apply_cam) => apply_cam(false),
                    None => crate::privacy::set_camera_state(
                        crate::privacy::CameraPrivacyState::Allowed,
                    ),
                };
                match result {
                    Ok(()) => restored_cam = true,
                    Err(err) => {
                        any_error = true;
                        extra_notes.push(format!("Camera restore failed: {err:#}"));
                    }
                }
            }
        }

        let _updated = update_record_at(&path, |rec| {
            if let Some(expected) = expected_generation {
                ensure!(
                    rec.generation == expected,
                    "Manual privacy lock changed concurrently"
                );
            }
            rec.active = false;
            rec.generation = rec.generation.saturating_add(1);
            rec.mic_owned_by_manual = false;
            rec.cam_owned_by_manual = false;
            rec.mic_preexisting_muted = None;
            rec.cam_preexisting_blocked = None;
            rec.last_state = if any_error {
                ManualLockState::Partial
            } else {
                ManualLockState::Inactive
            };
            rec.last_detail = extra_notes.first().cloned();
            Ok(())
        })?;
        let mut report = status(policy, settings)?;
        report.restored_microphone = restored_mic;
        report.restored_camera = restored_cam;
        report.notes.extend(extra_notes);
        if any_error {
            report.effective = ManualLockState::Partial;
        }
        Ok(report)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn never_reports_applied_when_only_one_resource_is_protected() {
        assert_eq!(
            derive_coordinated_state(true, Some(true), Some(true), false, false),
            ManualLockState::Applied
        );
        assert_eq!(
            derive_coordinated_state(true, Some(true), Some(false), false, false),
            ManualLockState::Partial
        );
        assert_eq!(
            derive_coordinated_state(true, Some(true), None, false, false),
            ManualLockState::Partial
        );
        assert_eq!(
            derive_coordinated_state(true, Some(true), Some(false), true, false),
            ManualLockState::Partial
        );
        assert_eq!(
            derive_coordinated_state(true, None, None, false, false),
            ManualLockState::Unknown
        );
        assert_eq!(
            derive_coordinated_state(false, Some(true), Some(true), false, false),
            ManualLockState::Inactive
        );
        assert_eq!(
            derive_coordinated_state(true, Some(false), Some(false), false, true),
            ManualLockState::Failed
        );
    }

    #[test]
    fn restoration_plan_preserves_preexisting_unknown_and_session_lock_protections() {
        let mut rec = ManualLockRecord {
            active: true,
            generation: 1,
            mic_preexisting_muted: Some(true),
            mic_owned_by_manual: false,
            cam_preexisting_blocked: Some(false),
            cam_owned_by_manual: true,
            ..Default::default()
        };
        let (rm, rc, notes) = restoration_plan(&rec, false, false, false);
        assert!(!rm);
        assert!(rc);
        assert!(notes.iter().any(|n| n.contains("already muted")));

        let (rm2, rc2, notes2) = restoration_plan(&rec, true, true, true);
        assert!(!rm2);
        assert!(!rc2);
        assert!(notes2.iter().any(|n| n.contains("session-lock")));

        rec.mic_preexisting_muted = None;
        rec.mic_owned_by_manual = false;
        rec.cam_preexisting_blocked = None;
        rec.cam_owned_by_manual = false;
        let (rm3, rc3, _) = restoration_plan(&rec, false, false, false);
        assert!(!rm3);
        assert!(!rc3);
    }

    #[test]
    fn record_persists_atomically_across_restarts() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("manual-privacy-lock.json");
        let updated = update_record_at(&path, |r| {
            r.active = true;
            r.generation = r.generation.saturating_add(1);
            r.origin = Some("cli".into());
            r.mic_preexisting_muted = Some(false);
            r.mic_owned_by_manual = true;
            r.last_state = ManualLockState::Partial;
            Ok(())
        })
        .unwrap();
        assert!(updated.active);
        assert_eq!(updated.generation, 1);
        let reloaded = load_record_at(&path).unwrap();
        assert_eq!(reloaded, updated);
    }
}
