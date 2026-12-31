//! On-demand native operations. Presentation never owns device authority.
use crate::{
    config::Policy,
    model::MicrophoneMuteState,
    platform::PlatformMonitor,
    settings::{PrivacyProfile, Settings},
};
use anyhow::{Context as _, Result, bail, ensure};
use serde::{Deserialize, Serialize};
use std::{
    sync::Arc,
    time::{Duration, Instant},
};

#[derive(Clone, Debug, Default)]
pub struct Context {
    pub policy: Option<Arc<Policy>>,
    pub explicit_policy: bool,
    pub applied_profile: Option<PrivacyProfile>,
    pub operational: bool,
    pub data_writable: bool,
    pub enforcement: Option<crate::watcher::enforcement::Runtime>,
    pub exit_owner: Option<super::exit_owner::Client>,
    pub observation_session: Option<super::session::Client>,
    #[cfg(windows)]
    pub camera_owner: Option<super::camera_owner::Client>,
}
impl Context {
    fn policy(&self) -> Result<Policy> {
        let mut policy = self
            .policy
            .as_deref()
            .context("The native owner's applied policy is unavailable")?
            .clone();
        if !self.explicit_policy {
            policy.profile = self
                .applied_profile
                .context("The observer has not confirmed its applied profile")?
                .assessment_profile();
        }
        Ok(policy)
    }
}

#[derive(Clone, Debug, Deserialize, PartialEq, Eq)]
#[serde(tag = "action", rename_all = "snake_case", deny_unknown_fields)]
pub enum Request {
    Controls {},
    ExitStatus {},
    SessionStatus {},
    SessionStart {
        requested_ms: u32,
    },
    SessionStop {},
    SessionCadence {
        requested_ms: u32,
    },
    SessionConfirm {
        token: String,
        consent: String,
    },
    Prepare {
        control: Control,
    },
    Commit {
        token: String,
        confirmation: String,
    },
    Devices {},
    Application {
        pid: u32,
    },
    ApplicationNext {
        cursor: String,
    },
    Paths {},
    Policy {},
    ValidatePolicy {
        path: Option<String>,
    },
    ClearHistory {
        confirmation: String,
    },
    Maintenance {},
    CheckUpdates {},
    RulesStatus {},
    RulesBlock {
        app_id: String,
        resource: String,
        duration_minutes: Option<u64>,
    },
    RulesRemove {
        rule_id: String,
    },
    NetworkStatus {},
    BusyDiagnostics {},
    AppIcons {
        paths: Vec<String>,
    },
    SettingsM3Get {},
    SettingsM3Set {
        detailed_notifications: Option<bool>,
        sound_enabled: Option<bool>,
        sound_mic_start: Option<bool>,
        sound_cam_start: Option<bool>,
        sound_stop: Option<bool>,
        sound_protection: Option<bool>,
        network_correlation_enabled: Option<bool>,
    },
    FavoritesList {},
    FavoritesAdd {
        app_id: String,
        display_name: String,
        kind: String,
    },
    FavoritesRemove {
        app_id: String,
    },
    AppAlertsList {},
    AppAlertsSet {
        app_id: String,
        display_name: String,
        mic_notifications: Option<bool>,
        cam_notifications: Option<bool>,
        sound_start: Option<bool>,
        sound_stop: Option<bool>,
    },
    AppAlertsReset {
        app_id: String,
    },
    ShortcutsGet {},
    ShortcutsSet {
        open_app: Option<String>,
        manual_lock: Option<String>,
        quick_controls: Option<String>,
    },
    PrivacyLockStatus {},
    PrivacyLockEnable {
        expected_generation: Option<u64>,
    },
    PrivacyLockDisable {
        expected_generation: Option<u64>,
    },
}
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
#[serde(tag = "kind", rename_all = "snake_case", deny_unknown_fields)]
pub enum Control {
    MicrophoneMute,
    MicrophoneRestore,
    CameraBlock,
    CameraAllow,
    CameraResume,
    CameraRestoreLegacy {
        instance_id: String,
    },
    CameraInspect,
    LockPolicy {
        microphone: bool,
        camera: bool,
        restore: bool,
    },
    Terminate {
        pid: u32,
    },
    CloseApplication {
        pid: u32,
    },
    AutomaticEnforcement {
        enabled: bool,
    },
    QuitEngine,
}
impl Request {
    pub fn validate(&self) -> Result<()> {
        match self {
            Self::Prepare {
                control: Control::Terminate { pid },
            }
            | Self::Prepare {
                control: Control::CloseApplication { pid },
            }
            | Self::Application { pid } => ensure!(*pid > 1, "Invalid process identity"),
            Self::ApplicationNext { cursor } => ensure!(
                cursor.len() == 32 && cursor.bytes().all(|b| b.is_ascii_hexdigit()),
                "Invalid application cursor"
            ),
            Self::Prepare {
                control: Control::CameraRestoreLegacy { instance_id },
            } => ensure!(
                !instance_id.trim().is_empty()
                    && instance_id.len() <= 2048
                    && !instance_id.chars().any(char::is_control),
                "An exact native camera instance ID is required"
            ),
            Self::ValidatePolicy { path: Some(path) } => ensure!(
                !path.is_empty() && path.len() <= 4096 && !path.chars().any(char::is_control),
                "Invalid policy file path"
            ),
            Self::Commit {
                token,
                confirmation,
            } => ensure!(
                token.len() == 32
                    && token.bytes().all(|b| b.is_ascii_hexdigit())
                    && confirmation == "apply_prepared_native_action",
                "Invalid native confirmation"
            ),
            Self::SessionStart { requested_ms } | Self::SessionCadence { requested_ms } => {
                super::session::validate_cadence(*requested_ms)?
            }
            Self::SessionConfirm { token, consent } => ensure!(
                token.len() == 32
                    && token.bytes().all(|b| b.is_ascii_hexdigit())
                    && consent == "confirm_observation_session",
                "Invalid observation session consent"
            ),
            Self::ClearHistory { confirmation } => ensure!(
                confirmation == "clear_only_recorded_history",
                "History removal requires explicit confirmation"
            ),
            Self::RulesBlock {
                app_id,
                resource,
                duration_minutes,
            } => {
                ensure!(
                    !app_id.trim().is_empty()
                        && app_id.len() <= 512
                        && !app_id.chars().any(char::is_control),
                    "Invalid application identifier"
                );
                crate::rules::RuleResource::from_wire(resource)?;
                if let Some(mins) = duration_minutes {
                    ensure!(
                        *mins >= 1 && *mins <= crate::rules::MAX_DURATION_MINUTES,
                        "Invalid rule duration"
                    );
                }
            }
            Self::RulesRemove { rule_id } => ensure!(
                !rule_id.trim().is_empty()
                    && rule_id.len() <= 128
                    && !rule_id.chars().any(char::is_control),
                "Invalid rule identifier"
            ),
            Self::AppIcons { paths } => {
                ensure!(paths.len() <= 16, "Too many icon requests");
                for path in paths {
                    ensure!(
                        path.len() <= 1024 && !path.chars().any(char::is_control),
                        "Invalid icon path"
                    );
                }
            }
            Self::FavoritesAdd {
                app_id,
                display_name,
                kind,
            } => {
                crate::m2_store::validate_stable_app_id(app_id)?;
                ensure!(
                    !display_name.trim().is_empty()
                        && display_name.len() <= 256
                        && !display_name.chars().any(char::is_control),
                    "Invalid application display name"
                );
                let _: crate::rules::AppIdentityKind =
                    serde_json::from_value(serde_json::Value::String(kind.clone()))
                        .context("Invalid application identity kind")?;
            }
            Self::FavoritesRemove { app_id } | Self::AppAlertsReset { app_id } => {
                crate::m2_store::validate_stable_app_id(app_id)?;
            }
            Self::AppAlertsSet {
                app_id,
                display_name,
                ..
            } => {
                crate::m2_store::validate_stable_app_id(app_id)?;
                ensure!(
                    !display_name.trim().is_empty()
                        && display_name.len() <= 256
                        && !display_name.chars().any(char::is_control),
                    "Invalid application display name"
                );
            }
            Self::ShortcutsSet {
                open_app,
                manual_lock,
                quick_controls,
            } => {
                let cfg = crate::m2_store::ShortcutConfig {
                    open_app: open_app.clone(),
                    manual_lock: manual_lock.clone(),
                    quick_controls: quick_controls.clone(),
                };
                let (_, conflicts) = cfg.validate_and_normalize()?;
                ensure!(
                    conflicts.is_empty(),
                    "Shortcut conflict between {}",
                    conflicts
                        .iter()
                        .map(|(a, b)| format!("{a} and {b}"))
                        .collect::<Vec<_>>()
                        .join(", ")
                );
            }
            _ => {}
        }
        Ok(())
    }
    // Commit authority comes only from the retained server-side preparation.
    // An explicit quit can be tested in a private owner without device rights.
    pub fn needs_operational(&self) -> bool {
        matches!(
            self,
            Self::Prepare { control } if !matches!(control, Control::QuitEngine)
        ) || matches!(
            self,
            Self::RulesBlock { .. }
                | Self::RulesRemove { .. }
                | Self::PrivacyLockEnable { .. }
                | Self::PrivacyLockDisable { .. }
        )
    }
    pub fn needs_data_write(&self) -> bool {
        matches!(
            self,
            Self::ClearHistory { .. }
                | Self::RulesBlock { .. }
                | Self::RulesRemove { .. }
                | Self::SettingsM3Set { .. }
                | Self::FavoritesAdd { .. }
                | Self::FavoritesRemove { .. }
                | Self::AppAlertsSet { .. }
                | Self::AppAlertsReset { .. }
                | Self::ShortcutsSet { .. }
                | Self::PrivacyLockEnable { .. }
                | Self::PrivacyLockDisable { .. }
        )
    }
}
#[derive(Clone, Debug, Serialize, PartialEq, Eq)]
pub struct NativeState {
    pub microphone: String,
    pub microphone_scope: &'static str,
    pub camera: String,
    pub camera_scope: &'static str,
    pub camera_requested: Option<bool>,
    pub camera_service: Option<bool>,
    pub camera_present: Option<usize>,
    pub camera_pending: Option<usize>,
    pub camera_error: Option<String>,
    pub microphone_error: Option<String>,
    pub can_mute: bool,
    pub can_restore: bool,
    pub can_camera: bool,
    pub can_resume: bool,
    pub can_inspect: bool,
    pub lock_microphone: bool,
    pub lock_camera: bool,
    pub restore_on_unlock: bool,
    pub lock_supported: bool,
    pub camera_lock_supported: bool,
}
#[derive(Clone, Debug, Serialize)]
pub struct Report {
    pub outcome: &'static str,
    pub state: Option<NativeState>,
    pub token: Option<String>,
    pub control: Option<Control>,
    pub data: serde_json::Value,
    pub error: Option<String>,
}
impl Report {
    fn data(value: serde_json::Value) -> Self {
        Self {
            outcome: "completed",
            state: None,
            token: None,
            control: None,
            data: value,
            error: None,
        }
    }
}
struct Prepared {
    token: String,
    control: Control,
    state: NativeState,
    process_instance: Option<String>,
    enforcement_lease: Option<crate::watcher::enforcement::Lease>,
    enforcement_policy: Option<(Arc<Policy>, Option<PrivacyProfile>, bool)>,
    #[cfg(windows)]
    camera_stamp: Option<super::camera_owner::Stamp>,
    created: Instant,
}
struct PreparedObservation {
    token: String,
    requested_ms: Option<u32>,
    revision: u64,
    created: Instant,
}
struct PreparedExit {
    token: String,
    revision: u64,
    created: Instant,
}
#[derive(Default)]
pub struct Session {
    prepared: Option<Prepared>,
    exit_prepared: Option<PreparedExit>,
    observation_prepared: Option<PreparedObservation>,
    application: Option<super::applications::Browser>,
}
impl Session {
    pub fn reset(&mut self) {
        self.reset_preparation();
        self.application = None;
    }
    fn reset_preparation(&mut self) {
        self.prepared = None;
        self.exit_prepared = None;
        self.observation_prepared = None;
    }
    fn take_prepared(&mut self, token: &str, now: Instant) -> Result<Prepared> {
        let prepared = self
            .prepared
            .take()
            .context("No current native confirmation; refresh and confirm again")?;
        let lifetime = if matches!(
            prepared.control,
            Control::Terminate { .. } | Control::CloseApplication { .. }
        ) {
            Duration::from_secs(3)
        } else {
            Duration::from_secs(30)
        };
        ensure!(
            prepared.token == token
                && now
                    .checked_duration_since(prepared.created)
                    .is_some_and(|elapsed| elapsed <= lifetime),
            "Native confirmation is stale or expired"
        );
        Ok(prepared)
    }
    pub fn execute(&mut self, request: Request, context: &Context) -> Result<Report> {
        request.validate()?;
        ensure!(
            !request.needs_operational() || context.operational,
            "Device/process commands are disabled in development mode"
        );
        ensure!(
            !request.needs_data_write() || context.data_writable,
            "Local history is read-only"
        );
        match request {
            Request::Controls {} => Ok(Report {
                state: Some(native_state(context)?),
                ..Report::data(serde_json::json!({
                    "enforcement_runtime":context.enforcement.as_ref().map(|owner| owner.status()).transpose()?,
                    "exit":context.exit_owner.as_ref().map(|owner| owner.status()).transpose()?,
                }))
            }),
            Request::SessionStatus {} => Ok(Report::data(serde_json::json!({
                "observation_session": context.observation_session.as_ref().map(|owner| owner.status()),
            }))),
            Request::SessionCadence { requested_ms } => {
                ensure!(
                    context.operational,
                    "Presentation cadence is disabled in development mode"
                );
                let owner = context
                    .observation_session
                    .as_ref()
                    .context("No native observation session owner")?;
                Ok(Report::data(
                    serde_json::json!({"observation_session": owner.set_cadence(requested_ms)?}),
                ))
            }
            Request::SessionStart { .. } | Request::SessionStop {} => {
                self.reset_preparation();
                ensure!(
                    context.operational && context.data_writable,
                    "Observation sessions are disabled in development mode"
                );
                let requested_ms = match request {
                    Request::SessionStart { requested_ms } => Some(requested_ms),
                    _ => None,
                };
                let owner = context
                    .observation_session
                    .as_ref()
                    .context("No native observation session owner")?;
                let revision = owner.prepare(requested_ms.is_some())?;
                let token = super::new_private_token()?;
                self.observation_prepared = Some(PreparedObservation {
                    token: token.clone(),
                    requested_ms,
                    revision,
                    created: Instant::now(),
                });
                Ok(Report {
                    outcome: "prepared",
                    token: Some(token),
                    ..Report::data(
                        serde_json::json!({"observation_confirmation": true, "confirmation_seconds": 30}),
                    )
                })
            }
            Request::SessionConfirm { token, .. } => {
                let prepared = self
                    .observation_prepared
                    .take()
                    .context("No current observation session confirmation")?;
                ensure!(
                    prepared.token == token
                        && prepared.created.elapsed() <= Duration::from_secs(30),
                    "Observation session confirmation is stale or expired"
                );
                ensure!(
                    context.operational && context.data_writable,
                    "Observation sessions are disabled in development mode"
                );
                let owner = context
                    .observation_session
                    .as_ref()
                    .context("No native observation session owner")?;
                let status = owner.execute(prepared.revision, prepared.requested_ms)?;
                Ok(Report::data(
                    serde_json::json!({"observation_session":status}),
                ))
            }
            Request::RulesStatus {} => {
                let overview = crate::rules::overview_default()?;
                Ok(Report::data(
                    serde_json::json!({ "rules_overview": overview }),
                ))
            }
            Request::RulesBlock {
                app_id,
                resource,
                duration_minutes,
            } => {
                ensure!(
                    context.operational && context.data_writable,
                    "Per-app rules are disabled in development mode"
                );
                let res = crate::rules::RuleResource::from_wire(&resource)?;
                let apps = crate::rules::discover_apps();
                let identity = crate::rules::resolve_app(&app_id, &apps)?;
                let store = crate::rules::default_store_path()?;
                let rule = crate::rules::block_app(
                    &store,
                    identity,
                    res,
                    duration_minutes,
                    crate::rules::RuleOrigin::Gui,
                )?;
                let overview = crate::rules::overview(&store)?;
                Ok(Report::data(serde_json::json!({
                    "rule": rule,
                    "rules_overview": overview,
                })))
            }
            Request::RulesRemove { rule_id } => {
                ensure!(
                    context.operational && context.data_writable,
                    "Per-app rules are disabled in development mode"
                );
                let store = crate::rules::default_store_path()?;
                let removed = crate::rules::remove_rule(&store, &rule_id)?;
                let overview = crate::rules::overview(&store)?;
                Ok(Report::data(serde_json::json!({
                    "removed": removed,
                    "rules_overview": overview,
                })))
            }
            Request::NetworkStatus {} => {
                let settings = Settings::load().unwrap_or_default();
                let accesses = if settings.network_correlation_enabled {
                    PlatformMonitor::new(context.policy().unwrap_or_default())
                        .and_then(|m| m.snapshot(crate::collector::CaptureScope::default()))
                        .map(|s| s.accesses)
                        .unwrap_or_default()
                } else {
                    Vec::new()
                };
                let report = crate::network_correlation::correlate_active(
                    &accesses,
                    settings.network_correlation_enabled,
                );
                Ok(Report::data(serde_json::json!({
                    "network_correlation": report,
                })))
            }
            Request::BusyDiagnostics {} => {
                let snapshot = PlatformMonitor::new(context.policy().unwrap_or_default())?
                    .snapshot(crate::collector::CaptureScope::default())?;
                let active: Vec<_> = snapshot
                    .accesses
                    .iter()
                    .filter(|a| a.activity == crate::model::Activity::Active)
                    .map(|a| {
                        serde_json::json!({
                            "resource": a.resource.wire_name(),
                            "application": a.application,
                            "friendly_name": crate::app_names::friendly_app_name(&a.application),
                            "unattributed": crate::app_names::is_unattributed(&a.application),
                            "pid": a.pid,
                            "device": a.device,
                            "confidence": a.confidence,
                            "started_at": a.started_at,
                            "executable": a.executable,
                        })
                    })
                    .collect();
                let ready: Vec<_> = snapshot
                    .accesses
                    .iter()
                    .filter(|a| a.activity == crate::model::Activity::Ready)
                    .map(|a| {
                        serde_json::json!({
                            "resource": a.resource.wire_name(),
                            "application": a.application,
                            "friendly_name": crate::app_names::friendly_app_name(&a.application),
                            "pid": a.pid,
                            "device": a.device,
                            "confidence": a.confidence,
                        })
                    })
                    .collect();
                Ok(Report::data(serde_json::json!({
                    "busy_diagnostics": {
                        "active": active,
                        "ready": ready,
                        "observation_gaps": snapshot.observation_gaps,
                        "collectors": snapshot.collectors,
                        "observed_at": chrono::Utc::now().to_rfc3339(),
                    }
                })))
            }
            Request::AppIcons { paths } => {
                let mut icons = serde_json::Map::new();
                for path in paths {
                    if let Some(b64) = crate::app_names::extract_icon_png_base64(&path) {
                        icons.insert(path, serde_json::Value::String(b64));
                    }
                }
                Ok(Report::data(serde_json::json!({ "icons": icons })))
            }
            Request::SettingsM3Get {} => {
                let settings = Settings::load().unwrap_or_default();
                Ok(Report::data(serde_json::json!({
                    "settings_m3": {
                        "detailed_notifications": settings.detailed_notifications,
                        "sound_enabled": settings.sound_enabled,
                        "sound_mic_start": settings.sound_mic_start,
                        "sound_cam_start": settings.sound_cam_start,
                        "sound_stop": settings.sound_stop,
                        "sound_protection": settings.sound_protection,
                        "network_correlation_enabled": settings.network_correlation_enabled,
                    }
                })))
            }
            Request::SettingsM3Set {
                detailed_notifications,
                sound_enabled,
                sound_mic_start,
                sound_cam_start,
                sound_stop,
                sound_protection,
                network_correlation_enabled,
            } => {
                ensure!(
                    context.data_writable,
                    "Settings are read-only in this session"
                );
                let updated = Settings::update_checked(|s| {
                    if let Some(v) = detailed_notifications {
                        s.detailed_notifications = v;
                    }
                    if let Some(v) = sound_enabled {
                        s.sound_enabled = v;
                    }
                    if let Some(v) = sound_mic_start {
                        s.sound_mic_start = v;
                    }
                    if let Some(v) = sound_cam_start {
                        s.sound_cam_start = v;
                    }
                    if let Some(v) = sound_stop {
                        s.sound_stop = v;
                    }
                    if let Some(v) = sound_protection {
                        s.sound_protection = v;
                    }
                    if let Some(v) = network_correlation_enabled {
                        s.network_correlation_enabled = v;
                    }
                    Ok(())
                })?;
                Ok(Report::data(serde_json::json!({
                    "settings_m3": {
                        "detailed_notifications": updated.detailed_notifications,
                        "sound_enabled": updated.sound_enabled,
                        "sound_mic_start": updated.sound_mic_start,
                        "sound_cam_start": updated.sound_cam_start,
                        "sound_stop": updated.sound_stop,
                        "sound_protection": updated.sound_protection,
                        "network_correlation_enabled": updated.network_correlation_enabled,
                    }
                })))
            }
            Request::FavoritesList {} => {
                let prefs = crate::m2_store::load().unwrap_or_default();
                let overview = crate::rules::overview_default().ok();
                let entries = crate::m2_store::enrich_favorites(
                    &prefs.favorites,
                    overview.as_ref().map_or(&[], |o| o.apps.as_slice()),
                    overview.as_ref().map_or(&[], |o| o.rules.as_slice()),
                );
                Ok(Report::data(serde_json::json!({ "favorites": entries })))
            }
            Request::FavoritesAdd {
                app_id,
                display_name,
                kind,
            } => {
                ensure!(
                    context.data_writable,
                    "Settings are read-only in this session"
                );
                let parsed_kind: crate::rules::AppIdentityKind =
                    serde_json::from_value(serde_json::Value::String(kind))?;
                let identity = crate::rules::AppIdentity {
                    kind: parsed_kind,
                    id: app_id.trim().to_owned(),
                    display_name: display_name.trim().to_owned(),
                };
                let prefs = crate::m2_store::update_checked(|p| {
                    p.add_favorite(identity)?;
                    Ok(())
                })?;
                let overview = crate::rules::overview_default().ok();
                let entries = crate::m2_store::enrich_favorites(
                    &prefs.favorites,
                    overview.as_ref().map_or(&[], |o| o.apps.as_slice()),
                    overview.as_ref().map_or(&[], |o| o.rules.as_slice()),
                );
                Ok(Report::data(serde_json::json!({ "favorites": entries })))
            }
            Request::FavoritesRemove { app_id } => {
                ensure!(
                    context.data_writable,
                    "Settings are read-only in this session"
                );
                let prefs = crate::m2_store::update_checked(|p| {
                    p.remove_favorite(&app_id);
                    Ok(())
                })?;
                let overview = crate::rules::overview_default().ok();
                let entries = crate::m2_store::enrich_favorites(
                    &prefs.favorites,
                    overview.as_ref().map_or(&[], |o| o.apps.as_slice()),
                    overview.as_ref().map_or(&[], |o| o.rules.as_slice()),
                );
                Ok(Report::data(serde_json::json!({ "favorites": entries })))
            }
            Request::AppAlertsList {} => {
                let prefs = crate::m2_store::load().unwrap_or_default();
                Ok(Report::data(
                    serde_json::json!({ "app_alerts": prefs.app_alerts }),
                ))
            }
            Request::AppAlertsSet {
                app_id,
                display_name,
                mic_notifications,
                cam_notifications,
                sound_start,
                sound_stop,
            } => {
                ensure!(
                    context.data_writable,
                    "Settings are read-only in this session"
                );
                let pref = crate::m2_store::AppAlertPref {
                    app_id: app_id.trim().to_owned(),
                    display_name: display_name.trim().to_owned(),
                    mic_notifications,
                    cam_notifications,
                    sound_start,
                    sound_stop,
                };
                let prefs = crate::m2_store::update_checked(|p| p.set_app_alert(pref))?;
                Ok(Report::data(
                    serde_json::json!({ "app_alerts": prefs.app_alerts }),
                ))
            }
            Request::AppAlertsReset { app_id } => {
                ensure!(
                    context.data_writable,
                    "Settings are read-only in this session"
                );
                let prefs = crate::m2_store::update_checked(|p| {
                    p.reset_app_alert(&app_id);
                    Ok(())
                })?;
                Ok(Report::data(
                    serde_json::json!({ "app_alerts": prefs.app_alerts }),
                ))
            }
            Request::ShortcutsGet {} => {
                let prefs = crate::m2_store::load().unwrap_or_default();
                Ok(Report::data(serde_json::json!({
                    "shortcuts": prefs.shortcuts,
                    "capability": crate::m2_store::shortcut_capability(),
                })))
            }
            Request::ShortcutsSet {
                open_app,
                manual_lock,
                quick_controls,
            } => {
                ensure!(
                    context.data_writable,
                    "Settings are read-only in this session"
                );
                let raw = crate::m2_store::ShortcutConfig {
                    open_app,
                    manual_lock,
                    quick_controls,
                };
                let (normalized, conflicts) = raw.validate_and_normalize()?;
                ensure!(
                    conflicts.is_empty(),
                    "Shortcut conflict detected; please choose unique combinations"
                );
                let prefs = crate::m2_store::update_checked(|p| {
                    p.shortcuts = normalized;
                    Ok(())
                })?;
                Ok(Report::data(serde_json::json!({
                    "shortcuts": prefs.shortcuts,
                    "capability": crate::m2_store::shortcut_capability(),
                })))
            }
            Request::PrivacyLockStatus {} => {
                let settings = Settings::load().unwrap_or_default();
                let policy = context.policy().unwrap_or_default();
                let report = crate::privacy_lock::status(&policy, &settings)?;
                Ok(Report::data(serde_json::json!({ "privacy_lock": report })))
            }
            Request::PrivacyLockEnable {
                expected_generation,
            } => {
                ensure!(
                    context.operational && context.data_writable,
                    "Manual coordinated privacy lock requires operational mode"
                );
                let policy = context.policy().unwrap_or_default();
                let settings = Settings::load().unwrap_or_default();
                let report = execute_manual_privacy_lock(
                    context,
                    &policy,
                    &settings,
                    true,
                    expected_generation,
                    "gui",
                )?;
                Ok(Report::data(serde_json::json!({ "privacy_lock": report })))
            }
            Request::PrivacyLockDisable {
                expected_generation,
            } => {
                ensure!(
                    context.operational && context.data_writable,
                    "Manual coordinated privacy lock requires operational mode"
                );
                let policy = context.policy().unwrap_or_default();
                let settings = Settings::load().unwrap_or_default();
                let report = execute_manual_privacy_lock(
                    context,
                    &policy,
                    &settings,
                    false,
                    expected_generation,
                    "gui",
                )?;
                Ok(Report::data(serde_json::json!({ "privacy_lock": report })))
            }
            Request::ExitStatus {} => Ok(Report::data(serde_json::json!({
                "exit":context.exit_owner.as_ref().map(|owner| owner.status()).transpose()?,
            }))),
            Request::Prepare {
                control: Control::QuitEngine,
            } => {
                self.reset_preparation();
                let revision = context
                    .exit_owner
                    .as_ref()
                    .context("No native exit owner")?
                    .prepare()?;
                let token = super::new_private_token()?;
                self.exit_prepared = Some(PreparedExit {
                    token: token.clone(),
                    revision,
                    created: Instant::now(),
                });
                Ok(Report {
                    outcome: "prepared",
                    state: None,
                    token: Some(token),
                    control: Some(Control::QuitEngine),
                    data: serde_json::json!({"confirmation_seconds":30}),
                    error: None,
                })
            }
            Request::Prepare { control } => {
                self.reset_preparation();
                let state = native_state(context)?;
                validate_control(&control, &state)?;
                #[cfg(windows)]
                let camera_stamp = camera_action(&control)
                    .map(|_| {
                        context
                            .camera_owner
                            .as_ref()
                            .context("Native camera coordinator unavailable")?
                            .prepare()
                    })
                    .transpose()?;
                let enforcement_lease = if matches!(control, Control::AutomaticEnforcement { .. }) {
                    context.policy()?.validate()?;
                    Some(
                        context
                            .enforcement
                            .as_ref()
                            .context("No native enforcement owner")?
                            .prepare()?,
                    )
                } else {
                    None
                };
                let enforcement_policy = enforcement_lease.map(|_| {
                    (
                        Arc::clone(context.policy.as_ref().expect("policy validated above")),
                        context.applied_profile,
                        context.explicit_policy,
                    )
                });
                let target = if let Control::Terminate { pid } | Control::CloseApplication { pid } =
                    control
                {
                    let target = process_access(pid, context)?;
                    let executable = target
                        .executable
                        .as_deref()
                        .context("Executable identity is unavailable")?;
                    let filename = std::path::Path::new(executable)
                        .file_name()
                        .and_then(|s| s.to_str())
                        .context("Executable identity is ambiguous")?;
                    ensure!(
                        !["mcw", "mcw-tray", "mcw.exe", "mcw-tray.exe"]
                            .iter()
                            .any(|name| filename.eq_ignore_ascii_case(name)),
                        "MicCamWatch engine/guard processes are not termination targets"
                    );
                    Some(target)
                } else {
                    None
                };
                let instance = target
                    .as_ref()
                    .map(|access| {
                        let identity = &access
                            .process
                            .as_ref()
                            .context("Process identity is unavailable")?
                            .instance_id;
                        ensure!(
                            !identity.is_empty() && identity.len() <= 1024,
                            "Process identity is ambiguous"
                        );
                        Ok::<_, anyhow::Error>(identity.clone())
                    })
                    .transpose()?;
                let target_description = target.map(|access| {
                    serde_json::json!({
                        "application": bounded(access.application), "pid": access.pid,
                        "executable": access.executable.map(bounded),
                        "instance": instance,
                    })
                });
                let token = super::new_private_token()?;
                self.prepared = Some(Prepared {
                    token: token.clone(),
                    control: control.clone(),
                    state: state.clone(),
                    process_instance: instance,
                    #[cfg(windows)]
                    camera_stamp,
                    enforcement_lease,
                    enforcement_policy,
                    created: Instant::now(),
                });
                let seconds = if matches!(
                    control,
                    Control::Terminate { .. } | Control::CloseApplication { .. }
                ) {
                    3
                } else {
                    30
                };
                Ok(Report {
                    outcome: "prepared",
                    state: Some(state),
                    token: Some(token),
                    control: Some(control),
                    data: serde_json::json!({"confirmation_seconds":seconds,"target":target_description}),
                    error: None,
                })
            }
            Request::Commit { token, .. } => {
                if let Some(prepared) = self.exit_prepared.take() {
                    self.prepared = None;
                    ensure!(
                        prepared.token == token
                            && prepared.created.elapsed() <= Duration::from_secs(30),
                        "Native exit confirmation stale or expired"
                    );
                    let result = context
                        .exit_owner
                        .as_ref()
                        .context("No native exit owner")
                        .and_then(|owner| owner.execute(prepared.revision));
                    let error = result.as_ref().err().map(|e| bounded(format!("{e:#}")));
                    return Ok(Report {
                        outcome: if error.is_some() {
                            "not_confirmed"
                        } else {
                            "completed"
                        },
                        state: None,
                        token: None,
                        control: Some(Control::QuitEngine),
                        data: serde_json::json!({"exit_requested":result.is_ok(),"engine_exit_confirmed":false,
                            "exit":context.exit_owner.as_ref().map(|owner| owner.status()).transpose()?}),
                        error,
                    });
                }
                // Consume BEFORE observation/effect. A failed/stale/expired request cannot be replayed.
                let prepared = self.take_prepared(&token, Instant::now())?;
                ensure!(
                    context.operational,
                    "Device/process commands are disabled in development mode"
                );
                let state = native_state(context)?;
                ensure!(
                    same_control_state(&prepared.state, &state, &prepared.control),
                    "Native state changed; refresh and confirm again"
                );
                validate_control(&prepared.control, &state)?;
                let result = if let Control::AutomaticEnforcement { enabled } = &prepared.control {
                    ensure!(
                        prepared.enforcement_policy.as_ref().is_some_and(
                            |(policy, profile, explicit)| context
                                .policy
                                .as_ref()
                                .is_some_and(|current| Arc::ptr_eq(policy, current))
                                && *profile == context.applied_profile
                                && *explicit == context.explicit_policy
                        ),
                        "Applied policy changed after preparation; confirm enforcement again"
                    );
                    context
                        .enforcement
                        .as_ref()
                        .context("No native enforcement owner")
                        .and_then(|owner| {
                            owner.set(
                                prepared
                                    .enforcement_lease
                                    .context("No retained enforcement revision")?,
                                *enabled,
                            )
                        })
                        .map(|status| serde_json::json!({"enforcement_runtime":status}))
                } else {
                    #[cfg(windows)]
                    let result = match camera_action(&prepared.control) {
                        Some(action) => context
                            .camera_owner
                            .as_ref()
                            .context("Native camera coordinator unavailable")
                            .and_then(|owner| {
                                owner.execute(
                                    action,
                                    prepared
                                        .camera_stamp
                                        .context("No retained native camera revision")?,
                                )
                            })
                            .map(|()| serde_json::Value::Null),
                        None => apply(
                            &prepared.control,
                            prepared.process_instance.as_deref(),
                            &state,
                        ),
                    };
                    #[cfg(not(windows))]
                    let result = apply(
                        &prepared.control,
                        prepared.process_instance.as_deref(),
                        &state,
                    );
                    result
                };
                let readback = native_state(context);
                let error = result.as_ref().err().map(|e| bounded(format!("{e:#}")));
                let state_error = readback
                    .as_ref()
                    .err()
                    .map(|e| bounded(format!("Native readback unavailable: {e:#}")));
                let mut error = error.or(state_error);
                if error.is_none() {
                    let confirmed = readback
                        .as_ref()
                        .ok()
                        .is_some_and(|actual| effect_confirmed(&prepared.control, actual))
                        && (!matches!(prepared.control, Control::CameraInspect)
                            || result.as_ref().is_ok_and(camera_inspection_confirmed));
                    if !confirmed {
                        error = Some("The native request completed, but the requested effective state was not confirmed; consult the actual state and scope.".into());
                    }
                }
                Ok(Report {
                    outcome: if error.is_some() {
                        "not_confirmed"
                    } else {
                        "completed"
                    },
                    state: readback.ok(),
                    token: None,
                    control: Some(prepared.control),
                    data: result.unwrap_or(serde_json::Value::Null),
                    error,
                })
            }
            Request::Devices {} => {
                let devices = PlatformMonitor::new(Policy::default())?.devices()?;
                let truncated = devices.len() > 128;
                let values: Vec<_> = devices.into_iter().take(128).map(|d| serde_json::json!({"resource":d.resource,"id":bounded(d.id),"name":bounded(d.name)})).collect();
                Ok(Report::data(
                    serde_json::json!({"devices":values,"truncated":truncated}),
                ))
            }
            Request::Application { pid } => {
                self.application = None;
                let mut browser =
                    super::applications::Browser::new(process_accesses(pid, context)?.collect())?;
                let page = browser.page(None)?;
                self.application = Some(browser);
                Ok(Report::data(page))
            }
            Request::ApplicationNext { cursor } => Ok(Report::data(
                self.application
                    .as_mut()
                    .context("No retained application snapshot; refresh")?
                    .page(Some(&cursor))?,
            )),
            Request::Paths {} => Ok(Report::data(serde_json::json!({
                "settings":crate::settings::settings_path()?.display().to_string(),
                "history":crate::history::path()?.display().to_string(),
                "default_policy":crate::settings::default_policy_path()?.display().to_string(),
                "explicit_policy":context.explicit_policy,
            }))),
            Request::Policy {} => {
                let policy = context.policy()?;
                policy.validate()?;
                Ok(policy_report(
                    policy,
                    "native owner's applied policy; not a new disk-file reload",
                ))
            }
            Request::ValidatePolicy { path } => match path {
                Some(path) => Ok(policy_report(read_policy_file(&path)?, &bounded(path))),
                None => {
                    let policy = context.policy()?;
                    policy.validate()?;
                    Ok(policy_report(policy, "native owner's applied policy"))
                }
            },
            Request::ClearHistory { .. } => {
                self.reset();
                crate::history::clear()?;
                Ok(Report::data(
                    serde_json::json!({"cleared":true,"history":crate::history::path()?.display().to_string(),"scope":"current history and its rotations only; preferences, explicit logs and protection records preserved"}),
                ))
            }
            Request::Maintenance {} => Ok(Report::data(super::maintenance::inspect()?)),
            Request::CheckUpdates {} => Ok(Report::data(super::maintenance::check_release()?)),
        }
    }
}
pub(super) fn application_details(access: crate::model::Access) -> serde_json::Value {
    let truncated = access.evidence.len() > 32
        || access.modules.len() > 32
        || access.evidence.iter().any(|e| e.detail.len() > 1024)
        || access.modules.iter().any(|m| m.len() > 1024)
        || access.application.len() > 1024
        || [
            access.executable.as_deref(),
            access.parent_name.as_deref(),
            access.device.as_deref(),
        ]
        .into_iter()
        .flatten()
        .any(|s| s.len() > 1024)
        || access.signature.as_ref().is_some_and(|s| {
            [s.signer.as_deref(), s.error.as_deref()]
                .into_iter()
                .flatten()
                .any(|s| s.len() > 1024)
        })
        || access.process.as_ref().is_some_and(|p| {
            p.ancestry.len() > 16
                || p.instance_id.len() > 1024
                || p.ancestry.iter().any(|a| a.name.len() > 1024)
                || [p.user.as_deref(), p.integrity.as_deref()]
                    .into_iter()
                    .flatten()
                    .any(|s| s.len() > 1024)
        });
    let evidence: Vec<_> = access
        .evidence
        .into_iter()
        .take(32)
        .map(|e| {
            serde_json::json!({
        "kind":e.kind,"source":e.source,"detail":bounded(e.detail)})
        })
        .collect();
    let signature = access.signature.map(|s| {
        serde_json::json!({
        "verified":s.verified,"signer":s.signer.map(bounded),"error":s.error.map(bounded)})
    });
    let process = access.process.map(|p| {
        let ancestry: Vec<_> = p.ancestry.into_iter().take(16).map(|a| serde_json::json!({
            "pid":a.pid,"name":bounded(a.name),"created_at_filetime":a.created_at_filetime})).collect();
        serde_json::json!({"instance":bounded(p.instance_id),"ancestry":ancestry,
            "user":p.user.map(bounded),"session_id":p.session_id,"integrity":p.integrity.map(bounded)})
    });
    let modules: Vec<_> = access.modules.into_iter().take(32).map(bounded).collect();
    serde_json::json!({"application":bounded(access.application),"pid":access.pid,
        "resource":access.resource,"activity":access.activity,"confidence":access.confidence,
        "risk":access.risk,"enforcement":access.enforcement,"executable":access.executable.map(bounded),
        "signature":signature,"evidence":evidence,"process":process,"modules":modules,
        "parent_pid":access.parent_pid,"parent_name":access.parent_name.map(bounded),
        "device":access.device.map(bounded),"started_at":access.started_at,"truncated":truncated})
}
fn read_policy_file(path: &str) -> Result<Policy> {
    use std::io::Read as _;
    const MAX_POLICY_BYTES: u64 = 1_048_576;
    let path = std::path::Path::new(path)
        .canonicalize()
        .context("Resolve selected policy file")?;
    let mut options = std::fs::OpenOptions::new();
    options.read(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt as _;
        options.custom_flags(libc::O_NONBLOCK | libc::O_CLOEXEC);
    }
    let file = options.open(&path).context("Open selected policy file")?;
    ensure!(
        file.metadata()?.is_file(),
        "Policy validation requires a regular file"
    );
    let mut text = String::new();
    file.take(MAX_POLICY_BYTES + 1).read_to_string(&mut text)?;
    ensure!(
        text.len() as u64 <= MAX_POLICY_BYTES,
        "Policy exceeds the1 MiB desktop validation limit"
    );
    Policy::from_toml(&text)
}
fn policy_report(policy: Policy, source: &str) -> Report {
    Report::data(serde_json::json!({"valid":true,"source":source,
        "profile":format!("{:?}",policy.profile).to_lowercase(),
        "trust_policy":format!("{:?}",policy.trust_policy).to_lowercase(),
        "action":format!("{:?}",policy.action).to_lowercase(),
        "rule_count":policy.applications.len(),
        "notice":"Validation only. No policy file or running observer was changed."}))
}
fn bounded(mut text: String) -> String {
    let mut end = text.len().min(1024);
    while !text.is_char_boundary(end) {
        end -= 1;
    }
    text.truncate(end);
    text
}
fn process_accesses(
    pid: u32,
    context: &Context,
) -> Result<impl Iterator<Item = crate::model::Access>> {
    let monitor = PlatformMonitor::new(context.policy()?)?;
    let snapshot = monitor.snapshot(crate::collector::CaptureScope {
        include_ready: true,
        ..Default::default()
    })?;
    Ok(snapshot
        .accesses
        .into_iter()
        .filter(move |a| a.pid == Some(pid)))
}
fn process_access(pid: u32, context: &Context) -> Result<crate::model::Access> {
    let mut matches = process_accesses(pid, context)?;
    let first = matches
        .next()
        .context("No current observed access is attributed to this process")?;
    let identity = first.process.as_ref().map(|process| &process.instance_id);
    ensure!(
        matches
            .all(|access| access.process.as_ref().map(|process| &process.instance_id) == identity),
        "Observed process identity is ambiguous"
    );
    Ok(first)
}
fn same_control_state(before: &NativeState, after: &NativeState, control: &Control) -> bool {
    match control {
        Control::MicrophoneMute | Control::MicrophoneRestore => {
            before.microphone == after.microphone
                && before.can_mute == after.can_mute
                && before.can_restore == after.can_restore
        }
        Control::LockPolicy { .. } => {
            before.lock_microphone == after.lock_microphone
                && before.lock_camera == after.lock_camera
                && before.restore_on_unlock == after.restore_on_unlock
        }
        Control::Terminate { .. } | Control::CloseApplication { .. } => true,
        Control::AutomaticEnforcement { .. } => true,
        _ => {
            before.camera == after.camera
                && before.camera_requested == after.camera_requested
                && before.camera_pending == after.camera_pending
        }
    }
}
fn effect_confirmed(control: &Control, actual: &NativeState) -> bool {
    match control {
        Control::CameraBlock => {
            actual.camera == "blocked"
                && (!cfg!(windows)
                    || (actual.camera_requested == Some(true)
                        && actual.camera_service == Some(true)))
        }
        Control::CameraAllow => {
            actual.camera == "allowed"
                && (!cfg!(windows)
                    || (actual.camera_requested == Some(false)
                        && actual.camera_service == Some(false)))
        }
        // The worker confirms restoration of the exact registered instance.
        // The remaining cameras can still be owned by the system or unknown.
        Control::CameraRestoreLegacy { .. } => actual.camera_requested == Some(false),
        Control::CameraResume => {
            actual.camera_requested == Some(true) && actual.camera_service == Some(true)
        }
        Control::MicrophoneMute => actual.microphone == "muted",
        Control::MicrophoneRestore => {
            !actual.can_restore
                && actual.microphone_error.is_none()
                && matches!(actual.microphone.as_str(), "muted" | "mixed" | "unmuted")
        }
        _ => true,
    }
}
fn camera_inspection_confirmed(data: &serde_json::Value) -> bool {
    data["complete_inventory"] == true
        && matches!(
            data["state"].as_str(),
            Some("allowed" | "blocked" | "system_managed")
        )
        && matches!(
            data["authorization"].as_str(),
            Some("not_requested" | "granted")
        )
}
fn merge_lock_preferences(
    settings: &mut Settings,
    expected: (bool, bool, bool),
    requested: (bool, bool, bool),
) -> Result<()> {
    ensure!(
        (
            settings.mute_on_lock,
            settings.block_camera_on_lock,
            settings.restore_on_unlock
        ) == expected,
        "Lock preferences changed concurrently; no values were overwritten"
    );
    (
        settings.mute_on_lock,
        settings.block_camera_on_lock,
        settings.restore_on_unlock,
    ) = requested;
    Ok(())
}
fn validate_control(control: &Control, state: &NativeState) -> Result<()> {
    match control {
        Control::MicrophoneMute => ensure!(
            !cfg!(windows) && state.can_mute,
            "Use the Windows microphone owner, or writable Unix input controls"
        ),
        Control::MicrophoneRestore => ensure!(
            !cfg!(windows) && state.can_restore,
            "No supported Unix original-state restoration is available"
        ),
        Control::CameraBlock | Control::CameraAllow => ensure!(
            state.can_camera,
            "Camera controls are unavailable; no authorization requested"
        ),
        Control::CameraResume => ensure!(
            cfg!(windows) && state.can_resume,
            "No stopped Windows camera protection is available to resume"
        ),
        Control::CameraRestoreLegacy { .. } => ensure!(
            cfg!(windows) && state.can_camera,
            "Explicit historical camera restoration requires the Windows coordinator"
        ),
        Control::CameraInspect => ensure!(
            cfg!(target_os = "macos") && state.can_inspect,
            "Expanded profile inspection is macOS-only"
        ),
        Control::LockPolicy {
            microphone, camera, ..
        } => {
            ensure!(
                !(*microphone || *camera) || state.lock_supported,
                "Automatic session lock protection is unavailable"
            );
            ensure!(
                !*camera || state.camera_lock_supported,
                "Automatic camera-on-lock is Windows-only"
            );
        }
        Control::Terminate { pid } => ensure!(
            *pid > 4 && *pid != std::process::id(),
            "Protected or ambiguous process target"
        ),
        Control::CloseApplication { pid } => ensure!(
            cfg!(target_os = "macos") && *pid > 4 && *pid != std::process::id(),
            "Normal application closure requires an identified macOS user application"
        ),
        Control::AutomaticEnforcement { .. } => {}
        Control::QuitEngine => bail!("Quit must use the native owner's separate exit contract"),
    }
    Ok(())
}
fn native_state(context: &Context) -> Result<NativeState> {
    let settings = Settings::load()?;
    let (microphone, originals) = match PlatformMonitor::new(Policy::default()) {
        Ok(monitor) => {
            #[cfg(unix)]
            let originals = if context.operational {
                monitor.has_microphone_originals()
            } else {
                Ok(false)
            };
            #[cfg(windows)]
            let originals = Ok::<bool, anyhow::Error>(false);
            (monitor.microphone_mute_state(), originals)
        }
        Err(error) => (Err(error), Ok(false)),
    };
    let can_mute = cfg!(unix)
        && context.operational
        && originals.is_ok()
        && microphone
            .as_ref()
            .is_ok_and(|s| *s != MicrophoneMuteState::Unavailable);
    let can_restore = can_mute && originals.as_ref().is_ok_and(|owned| *owned);
    let mut state = NativeState {
        microphone: microphone
            .as_ref()
            .map(|s| format!("{s:?}").to_lowercase())
            .unwrap_or_else(|_| "unknown".into()),
        microphone_error: microphone
            .err()
            .or_else(|| originals.err())
            .map(|e| bounded(format!("{e:#}"))),
        microphone_scope: if cfg!(windows) {
            "windows_endpoint_sdk_mute"
        } else if cfg!(target_os = "linux") {
            "linux_pipewire_input_mute"
        } else {
            "macos_coreaudio_input_mute"
        },
        camera: "unknown".into(),
        camera_scope: if cfg!(windows) {
            "windows_pnp_camera"
        } else if cfg!(target_os = "linux") {
            "linux_uvc_camera"
        } else {
            "macos_owned_camera_profile"
        },
        camera_requested: None,
        camera_service: None,
        camera_present: None,
        camera_pending: None,
        camera_error: None,
        can_mute,
        can_restore,
        can_camera: true,
        can_resume: false,
        can_inspect: cfg!(target_os = "macos"),
        lock_microphone: settings.mute_on_lock,
        lock_camera: settings.block_camera_on_lock,
        restore_on_unlock: settings.restore_on_unlock,
        lock_supported: !cfg!(target_os = "macos"),
        camera_lock_supported: cfg!(windows),
    };
    #[cfg(windows)]
    match crate::privacy::camera_observation() {
        Ok(camera) => {
            state.camera = if camera.present_total == 0
                || camera.unknown_devices > 0
                || camera.pending_restore > 0
            {
                "unknown".into()
            } else {
                camera.state.as_str().into()
            };
            state.camera_requested = Some(camera.desired_blocked);
            state.camera_service = Some(camera.helper_active);
            state.camera_present = Some(camera.present_total);
            state.camera_pending = Some(camera.pending_restore);
            let owner_available = context
                .camera_owner
                .as_ref()
                .is_some_and(|owner| owner.prepare().is_ok());
            state.can_camera = owner_available;
            state.can_resume = camera.desired_blocked && !camera.helper_active && owner_available;
            state.camera_error = camera.detail.map(bounded);
            if !owner_available {
                let detail = state.camera_error.take().unwrap_or_default();
                state.camera_error = Some(bounded(format!(
                    "{detail}\nNative camera coordinator busy or unavailable; no action is enabled."
                )));
            }
        }
        Err(error) => {
            state.can_camera = false;
            state.camera_error = Some(bounded(format!("{error:#}")));
        }
    }
    #[cfg(not(windows))]
    match crate::privacy::camera_state() {
        Ok(camera) => state.camera = camera.as_str().into(),
        Err(error) => state.camera_error = Some(bounded(format!("{error:#}"))),
    }
    #[cfg(target_os = "linux")]
    if let Err(error) = crate::privacy::camera_control_preflight() {
        state.can_camera = false;
        state.camera_error = Some(bounded(format!("{error:#}")));
    }
    Ok(state)
}
fn apply(
    control: &Control,
    expected_instance: Option<&str>,
    before: &NativeState,
) -> Result<serde_json::Value> {
    match control {
        #[cfg(not(windows))]
        Control::MicrophoneMute | Control::MicrophoneRestore => {
            let count = PlatformMonitor::new(Policy::default())?
                .set_microphone_mute(matches!(control, Control::MicrophoneMute))?;
            return Ok(
                serde_json::json!({"changed":count,"restoration":"Existing native owned-original semantics; a mixed/premuted aggregate is not blindly unmuted"}),
            );
        }
        #[cfg(not(windows))]
        Control::CameraBlock => {
            crate::privacy::set_camera_state(crate::privacy::CameraPrivacyState::Blocked)?
        }
        #[cfg(not(windows))]
        Control::CameraAllow => {
            crate::privacy::set_camera_state(crate::privacy::CameraPrivacyState::Allowed)?
        }
        #[cfg(target_os = "macos")]
        Control::CameraInspect => {
            let mut inspection = crate::privacy::camera_inspection(true)?;
            inspection.detail = bounded(inspection.detail);
            return Ok(serde_json::to_value(inspection)?);
        }
        Control::LockPolicy {
            microphone,
            camera,
            restore,
        } => {
            Settings::update_checked(|s| {
                merge_lock_preferences(
                    s,
                    (
                        before.lock_microphone,
                        before.lock_camera,
                        before.restore_on_unlock,
                    ),
                    (*microphone, *camera, *restore),
                )
            })?;
            let saved = Settings::load()?;
            ensure!(
                (
                    saved.mute_on_lock,
                    saved.block_camera_on_lock,
                    saved.restore_on_unlock
                ) == (*microphone, *camera, *restore),
                "Lock policy readback does not confirm the requested values"
            );
        }
        Control::Terminate { pid } => {
            let instance = expected_instance
                .filter(|s| !s.is_empty())
                .context("No retained process instance; target is ambiguous")?;
            crate::platform::terminate_process_by_pid(*pid, instance)?;
            return Ok(serde_json::json!({"pid":pid,"instance":instance,
                "native_termination_request_accepted":true,"process_exit_confirmed":false}));
        }
        #[cfg(target_os = "macos")]
        Control::CloseApplication { pid } => {
            let instance = expected_instance
                .filter(|s| !s.is_empty())
                .context("No retained application instance")?;
            let state = crate::platform::unix::native_effect(
                "close-application",
                &[&pid.to_string(), instance],
            )?;
            ensure!(
                state.as_deref() == Some("application_exited"),
                "Application exit was not confirmed"
            );
            return Ok(serde_json::json!({"application_exit_confirmed": true}));
        }
        #[allow(unreachable_patterns)]
        _ => bail!("This native control is not supported on this platform"),
    }
    Ok(serde_json::Value::Null)
}

/// Shared execution path for manual coordinated privacy lock (GUI IPC).
pub fn execute_manual_privacy_lock(
    context: &Context,
    policy: &Policy,
    settings: &Settings,
    enable: bool,
    expected_generation: Option<u64>,
    origin: &str,
) -> Result<crate::privacy_lock::ManualLockReport> {
    #[cfg(windows)]
    let cam_cb = context.camera_owner.as_ref().map(|owner| {
        move |block: bool| {
            let action = if block {
                super::camera_owner::Action::Block
            } else {
                super::camera_owner::Action::Allow
            };
            owner
                .prepare()
                .and_then(|stamp| owner.execute(action, stamp))
        }
    });
    #[cfg(windows)]
    let cam_ref: Option<&dyn Fn(bool) -> Result<()>> =
        cam_cb.as_ref().map(|f| f as &dyn Fn(bool) -> Result<()>);
    #[cfg(not(windows))]
    let cam_ref: Option<&dyn Fn(bool) -> Result<()>> = None;
    let _ = context;
    crate::privacy_lock::execute(
        policy,
        settings,
        enable,
        expected_generation,
        origin,
        cam_ref,
    )
}

#[cfg(windows)]
fn camera_action(control: &Control) -> Option<super::camera_owner::Action> {
    use super::camera_owner::Action;
    match control {
        Control::CameraBlock => Some(Action::Block),
        Control::CameraAllow => Some(Action::Allow),
        Control::CameraResume => Some(Action::Resume),
        Control::CameraRestoreLegacy { instance_id } => Some(Action::RestoreLegacy {
            instance_id: instance_id.clone(),
        }),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn policy_validation_uses_the_native_parser_and_rejects_oversized_or_nonregular_inputs() {
        let directory = tempfile::tempdir().unwrap();
        let path = directory.path().join("selected-policy.toml");
        std::fs::write(&path, b"profile = \"strict\"\n").unwrap();
        let parsed = read_policy_file(path.to_str().unwrap()).unwrap();
        assert_eq!(parsed.profile, crate::config::Profile::Strict);
        std::fs::write(&path, b"profile = \"invented\"\n").unwrap();
        assert!(read_policy_file(path.to_str().unwrap()).is_err());
        use std::io::{Read as _, Write as _};
        let header = b"profile = \"strict\"\n";
        let mut file = std::fs::File::create(&path).unwrap();
        file.write_all(header).unwrap();
        std::io::copy(
            &mut std::io::repeat(b' ').take(1_048_576 - header.len() as u64),
            &mut file,
        )
        .unwrap();
        drop(file);
        assert_eq!(
            read_policy_file(path.to_str().unwrap()).unwrap().profile,
            crate::config::Profile::Strict
        );
        std::fs::OpenOptions::new()
            .append(true)
            .open(&path)
            .unwrap()
            .write_all(b" ")
            .unwrap();
        assert!(read_policy_file(path.to_str().unwrap()).is_err());
        assert!(read_policy_file(directory.path().to_str().unwrap()).is_err());
    }

    fn state() -> NativeState {
        NativeState {
            microphone: "unmuted".into(),
            microphone_scope: "test-owned input",
            camera: "unknown".into(),
            camera_scope: "test-owned camera",
            camera_requested: None,
            camera_service: None,
            camera_present: None,
            camera_pending: None,
            camera_error: None,
            microphone_error: None,
            can_mute: false,
            can_restore: false,
            can_camera: false,
            can_resume: false,
            can_inspect: false,
            lock_microphone: false,
            lock_camera: false,
            restore_on_unlock: true,
            lock_supported: false,
            camera_lock_supported: false,
        }
    }
    fn prepared(control: Control, now: Instant) -> Session {
        Session {
            prepared: Some(Prepared {
                token: "a".repeat(32),
                control,
                state: state(),
                process_instance: Some("retained-native-instance".into()),
                enforcement_lease: None,
                enforcement_policy: None,
                #[cfg(windows)]
                camera_stamp: None,
                created: now,
            }),
            ..Default::default()
        }
    }
    #[test]
    fn confirmation_is_single_use_expiring_and_invalidated_on_session_reset() {
        let now = Instant::now();
        let mut session = prepared(Control::Terminate { pid: 12345 }, now);
        let accepted = session
            .take_prepared(&"a".repeat(32), now + Duration::from_secs(2))
            .unwrap();
        assert_eq!(
            accepted.process_instance.as_deref(),
            Some("retained-native-instance")
        );
        assert!(session.take_prepared(&"a".repeat(32), now).is_err());
        for (token, elapsed) in [
            ("b".repeat(32), Duration::ZERO),
            ("a".repeat(32), Duration::from_secs(4)),
        ] {
            let mut session = prepared(Control::Terminate { pid: 12345 }, now);
            assert!(session.take_prepared(&token, now + elapsed).is_err());
            assert!(session.prepared.is_none());
        }
        let mut session = prepared(Control::CameraBlock, now);
        assert!(
            session
                .take_prepared(&"a".repeat(32), now + Duration::from_secs(31))
                .is_err()
        );
        let mut session = prepared(Control::MicrophoneRestore, now);
        session.reset();
        assert!(session.take_prepared(&"a".repeat(32), now).is_err());
    }
    #[test]
    fn effective_readback_never_promotes_unknown_or_mixed_to_requested_protection() {
        let mut actual = state();
        assert!(!effect_confirmed(&Control::CameraBlock, &actual));
        actual.camera = "allowed".into();
        #[cfg(windows)]
        {
            assert!(!effect_confirmed(&Control::CameraAllow, &actual));
            actual.camera_requested = Some(false);
            actual.camera_service = Some(true);
            assert!(!effect_confirmed(&Control::CameraAllow, &actual));
            actual.camera_service = Some(false);
        }
        assert!(effect_confirmed(&Control::CameraAllow, &actual));
        assert!(!effect_confirmed(&Control::CameraBlock, &actual));
        actual.camera = "blocked".into();
        #[cfg(windows)]
        {
            assert!(!effect_confirmed(&Control::CameraBlock, &actual));
            actual.camera_requested = Some(true);
            actual.camera_service = Some(false);
            assert!(!effect_confirmed(&Control::CameraResume, &actual));
            actual.camera_service = Some(true);
            assert!(effect_confirmed(&Control::CameraResume, &actual));
        }
        assert!(effect_confirmed(&Control::CameraBlock, &actual));
        actual.microphone = "mixed".into();
        assert!(!effect_confirmed(&Control::MicrophoneMute, &actual));
        actual.microphone = "muted".into();
        assert!(effect_confirmed(&Control::MicrophoneMute, &actual));
    }
    #[test]
    fn restoration_requires_owned_controls_to_clear_and_a_known_readback() {
        let mut before = state();
        before.microphone = "mixed".into();
        before.can_mute = true;
        before.can_restore = true;
        let mut after = before.clone();
        assert!(!effect_confirmed(&Control::MicrophoneRestore, &after));
        after.can_restore = false;
        assert!(!same_control_state(
            &before,
            &after,
            &Control::MicrophoneRestore
        ));
        assert!(effect_confirmed(&Control::MicrophoneRestore, &after));
        after.microphone_error = Some("restoration journal unreadable".into());
        assert!(!effect_confirmed(&Control::MicrophoneRestore, &after));
        after.microphone_error = None;
        after.microphone = "unavailable".into();
        assert!(!effect_confirmed(&Control::MicrophoneRestore, &after));
    }
    #[test]
    fn inspection_only_confirms_complete_authorized_or_passive_inventory() {
        for authorization in ["cancelled", "denied", "invalid"] {
            assert!(!camera_inspection_confirmed(&serde_json::json!({
                "authorization":authorization, "complete_inventory":false, "state":"unknown"
            })));
        }
        assert!(!camera_inspection_confirmed(&serde_json::json!({
            "authorization":"not_requested", "complete_inventory":false, "state":"blocked"
        })));
        assert!(camera_inspection_confirmed(&serde_json::json!({
            "authorization":"granted", "complete_inventory":true, "state":"system_managed"
        })));
    }
    #[test]
    fn a_concurrent_lock_preference_change_is_not_overwritten_and_unrelated_preferences_survive() {
        let mut settings = Settings {
            history_enabled: false,
            profile: PrivacyProfile::Meeting,
            mute_on_lock: false,
            block_camera_on_lock: false,
            restore_on_unlock: true,
            ..Settings::default()
        };
        let saved = serde_json::to_value(&settings).unwrap();
        assert!(
            merge_lock_preferences(&mut settings, (true, false, true), (false, true, false))
                .is_err()
        );
        assert_eq!(serde_json::to_value(&settings).unwrap(), saved);
        merge_lock_preferences(&mut settings, (false, false, true), (true, false, false)).unwrap();
        assert!(settings.mute_on_lock);
        assert!(!settings.restore_on_unlock);
        assert!(!settings.history_enabled);
        assert_eq!(settings.profile, PrivacyProfile::Meeting);
        let before = state();
        let mut changed = state();
        changed.lock_camera = true;
        assert!(!same_control_state(
            &before,
            &changed,
            &Control::LockPolicy {
                microphone: true,
                camera: false,
                restore: false
            }
        ));
    }
    #[test]
    fn unknown_actions_fields_and_invalid_confirmations_are_refused() {
        assert!(serde_json::from_str::<Request>(r#"{"action":"execute","argv":[]}"#).is_err());
        assert!(
            serde_json::from_str::<Request>(r#"{"action":"controls","elevate":true}"#).is_err()
        );
        assert!(
            Request::Commit {
                token: "a".repeat(32),
                confirmation: "yes".into()
            }
            .validate()
            .is_err()
        );
        assert!(
            Request::ClearHistory {
                confirmation: "all_data".into()
            }
            .validate()
            .is_err()
        );
    }
    #[test]
    fn development_cannot_prepare_or_replay_any_hardware_or_process_action() {
        let mut session = Session::default();
        let context = Context::default();
        for control in [
            Control::MicrophoneMute,
            Control::CameraBlock,
            Control::Terminate { pid: 12345 },
            Control::CloseApplication { pid: 12345 },
            Control::AutomaticEnforcement { enabled: true },
        ] {
            assert!(
                session
                    .execute(Request::Prepare { control }, &context)
                    .is_err()
            );
        }
        assert!(
            session
                .execute(
                    Request::Commit {
                        token: "a".repeat(32),
                        confirmation: "apply_prepared_native_action".into()
                    },
                    &context
                )
                .is_err()
        );
        assert!(session.prepared.is_none());
        let mut session = prepared(Control::CameraBlock, Instant::now());
        assert!(
            session
                .execute(
                    Request::Commit {
                        token: "a".repeat(32),
                        confirmation: "apply_prepared_native_action".into()
                    },
                    &context
                )
                .is_err()
        );
        assert!(
            session.prepared.is_none(),
            "A mode change must retire the old hardware authority"
        );
    }
    #[test]
    fn missing_applied_policy_is_not_replaced_with_default_assessment() {
        let context = Context {
            policy: Some(Arc::new(Policy::default())),
            ..Default::default()
        };
        assert!(context.policy().is_err());
        let explicit = Context {
            explicit_policy: true,
            ..context
        };
        assert!(explicit.policy().is_ok());
    }
    #[test]
    fn process_authority_never_comes_from_an_arbitrary_instance_in_the_wire() {
        assert!(serde_json::from_str::<Request>(r#"{"action":"prepare","control":{"kind":"terminate","pid":12345,"instance":"forged"}}"#).is_err());
    }
    #[test]
    fn quit_uses_its_native_owner_without_device_readback_and_consumes_bad_confirmations() {
        let mut session = Session::default();
        assert!(
            session
                .execute(
                    Request::Prepare {
                        control: Control::QuitEngine
                    },
                    &Context::default()
                )
                .is_err()
        );
        let (client, owner) = super::super::exit_owner::channel();
        owner.poll(true);
        let context = Context {
            exit_owner: Some(client),
            ..Default::default()
        };
        let prepared = session
            .execute(
                Request::Prepare {
                    control: Control::QuitEngine,
                },
                &context,
            )
            .unwrap();
        assert!(prepared.state.is_none()); // Quitting is not gated on a device/settings probe.
        assert!(!context.operational); // No hardware permission was granted for this quit.
        assert!(
            session
                .execute(
                    Request::Commit {
                        token: "b".repeat(32),
                        confirmation: "apply_prepared_native_action".into()
                    },
                    &context
                )
                .is_err()
        );
        assert!(
            session
                .execute(
                    Request::Commit {
                        token: prepared.token.unwrap(),
                        confirmation: "apply_prepared_native_action".into()
                    },
                    &context
                )
                .is_err()
        );
        assert!(!owner.requested());
        let _ = session
            .execute(
                Request::Prepare {
                    control: Control::QuitEngine,
                },
                &context,
            )
            .unwrap();
        session.reset();
        assert!(session.exit_prepared.is_none());
    }
}
