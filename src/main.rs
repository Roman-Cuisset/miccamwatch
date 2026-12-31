use anyhow::Result;
#[cfg(any(windows, target_os = "linux", target_os = "macos"))]
use miccamwatch::frontends::cli::CameraCommand;
#[cfg(not(windows))]
use miccamwatch::model::DiagnosticStatus;
#[cfg(not(windows))]
use miccamwatch::model::MicrophoneMuteState;
#[cfg(any(windows, target_os = "linux", target_os = "macos"))]
use miccamwatch::privacy;
#[cfg(any(windows, target_os = "linux", target_os = "macos"))]
use miccamwatch::watcher;
use miccamwatch::{
    autostart,
    frontends::{
        cli::{AutostartCommand, LockPolicyCommand, NotificationCommand, TrayCommand},
        tray, tui,
    },
    uninstall, updater,
};
use miccamwatch::{
    collector::CaptureScope,
    config::{DefensiveAction, Policy, Profile},
    frontends::cli::{Cli, Command, ConfigCommand, HistoryCommand, ProfileArg, RulesCommand},
    history,
    i18n::Language,
    model::{CollectorHealth, CollectorState},
    output,
    platform::PlatformMonitor,
    settings,
    settings::{PrivacyProfile, Settings},
};
use std::process::ExitCode;
#[cfg(any(windows, target_os = "linux", target_os = "macos"))]
use std::time::Duration;

fn main() -> ExitCode {
    match run() {
        Ok(code) => ExitCode::from(code),
        Err(error) => {
            eprintln!("mcw: {error:#}");
            ExitCode::from(2)
        }
    }
}

/// Handle opt-in development before parsing/initializing operational controls.
#[cfg(any(target_os = "linux", target_os = "macos"))]
fn run_development_frontend() -> Result<Option<u8>> {
    let arguments = std::env::args_os().skip(1).collect::<Vec<_>>();
    if !arguments
        .iter()
        .any(|a| a == "--read-only-development" || a == "--settings-development")
    {
        return Ok(None);
    }
    #[cfg(not(feature = "flutter-desktop"))]
    anyhow::bail!("Development modes require flutter-desktop; no collector or controls started");
    #[cfg(feature = "flutter-desktop")]
    {
        let mut mode = None;
        let mut open = false;
        let mut theme = "light";
        let mut arguments = arguments.iter();
        while let Some(argument) = arguments.next() {
            if argument == "--read-only-development" || argument == "--settings-development" {
                anyhow::ensure!(mode.is_none(), "Exactly one development mode is required");
                mode = Some(argument == "--settings-development");
            } else if argument == "--open" {
                anyhow::ensure!(!open, "Repeated --open");
                open = true;
            } else if argument == "--desktop-theme" {
                theme = arguments
                    .next()
                    .and_then(|a| a.to_str())
                    .filter(|a| matches!(*a, "light" | "dark"))
                    .ok_or_else(|| anyhow::anyhow!("Expected light or dark desktop theme"))?;
            } else {
                anyhow::bail!("Unsupported development argument");
            }
        }
        if mode == Some(true) {
            tray::run_settings_development(Language::detect(), open, theme)?;
        } else {
            tray::run_read_only_development(Language::detect(), open, theme)?;
        }
        Ok(Some(0))
    }
}

fn run() -> Result<u8> {
    #[cfg(any(target_os = "linux", target_os = "macos"))]
    if let Some(code) = run_development_frontend()? {
        return Ok(code);
    }
    let cli = Cli::parse_localized();
    #[cfg(all(target_os = "linux", feature = "packaged-desktop"))]
    let _package_lease = if matches!(&cli.command, Command::Uninstall) {
        None
    } else {
        uninstall::hold_process_lease()?
    };
    #[cfg(windows)]
    match &cli.command {
        Command::MicrophoneGuard => {
            miccamwatch::platform::run_microphone_protection_service()?;
            return Ok(0);
        }
        Command::CameraGuard { bootstrap } => {
            privacy::run_camera_protection_service(bootstrap)?;
            return Ok(0);
        }
        Command::UninstallWorker {
            parent_pid,
            parent_created,
        } => return uninstall::run_worker(*parent_pid, *parent_created),
        #[cfg(feature = "packaged-desktop")]
        Command::UpdateWorker {
            parent_pid,
            parent_created,
            fingerprint,
        } => return updater::run_worker(*parent_pid, *parent_created, fingerprint),
        #[cfg(feature = "packaged-desktop")]
        Command::RecoverUpdate { repair } => return updater::recover(*repair),
        #[cfg(feature = "packaged-desktop")]
        Command::RecoverMsi { msi } => return updater::prepare_legacy_recovery(msi),
        Command::PortableReceipt => {
            println!("{}", uninstall::portable_receipt()?);
            return Ok(0);
        }
        _ => {}
    }
    if matches!(&cli.command, Command::Uninstall) {
        return uninstall::run();
    }
    #[cfg(feature = "flutter-desktop")]
    if matches!(&cli.command, Command::Update) {
        // Dispatch before loading preferences/policy or opening native monitors.
        return updater::update().map(|()| 0);
    }
    #[cfg(all(windows, feature = "packaged-desktop"))]
    let _package_lease = updater::hold_runtime_lease()?;
    #[cfg(windows)]
    if let Command::Tray { command, .. } = &cli.command
        && matches!(command, None | Some(TrayCommand::Run | TrayCommand::Open))
        && (cli.config.is_none() || matches!(command, Some(TrayCommand::Open)))
        && tray::reuse_running(matches!(command, Some(TrayCommand::Open)))?
    {
        return Ok(0);
    }
    #[cfg(unix)]
    if matches!(
        &cli.command,
        Command::Tray {
            command: Some(TrayCommand::Open),
            ..
        }
    ) && tray::open_running()?
    {
        return Ok(0);
    }
    #[cfg(unix)]
    let tray_eventlog = match &cli.command {
        Command::Tray { eventlog, .. } => *eventlog,
        _ => false,
    };
    #[cfg(unix)]
    if matches!(
        &cli.command,
        Command::Autostart {
            command: AutostartCommand::Refresh
        }
    ) {
        // Installer refresh depends only on the existing owned registration,
        // not on whether an unrelated capture policy currently validates.
        autostart::refresh_if_enabled(env!("CARGO_PKG_VERSION"))?;
        #[cfg(target_os = "linux")]
        updater::refresh_desktop_integration()?;
        return Ok(0);
    }
    let no_color = match &cli.command {
        Command::Status(opts) => opts.output.no_color,
        Command::Watch(opts) => opts.output.no_color,
        Command::Devices(opts) => opts.no_color,
        Command::Explain(opts) => opts.output.no_color,
        Command::Doctor(opts) => opts.no_color,
        #[cfg(target_os = "macos")]
        Command::Camera {
            command: CameraCommand::Inspect { output, .. },
        } => output.no_color,
        _ => false,
    };
    if no_color {
        colored::control::set_override(false);
    }
    #[cfg(windows)]
    if !no_color {
        let _ = colored::control::set_virtual_terminal(true);
    }
    let mut settings = Settings::load()?;
    let default_policy = settings::default_policy_path()?;
    let policy_path = cli
        .config
        .as_deref()
        .or_else(|| default_policy.exists().then_some(default_policy.as_path()));
    let mut policy = Policy::load(policy_path)?;
    if cli.config.is_none() && !default_policy.exists() {
        policy.profile = match settings.profile {
            PrivacyProfile::Private => Profile::Strict,
            PrivacyProfile::Development => Profile::Conservative,
            PrivacyProfile::Meeting | PrivacyProfile::Balanced => Profile::Balanced,
        };
    }
    let lang = cli
        .lang
        .or_else(|| policy.language.as_deref().and_then(Language::from_code))
        .unwrap_or_else(Language::detect);
    match cli.command {
        Command::Status(options) => {
            let monitor = PlatformMonitor::new(policy.clone())?;
            let snapshot = monitor.snapshot((&options.filter).into())?;
            let has_access = snapshot
                .accesses
                .iter()
                .any(|access| options.filter.risk.is_none_or(|risk| access.risk >= risk));
            let code = status_exit_code(has_access, &snapshot.collectors);
            #[cfg(windows)]
            {
                let microphone = monitor.microphone_protection_status();
                let camera = privacy::camera_observation();
                let microphone_error = microphone.as_ref().err().map(|error| format!("{error:#}"));
                let camera_error = camera.as_ref().err().map(|error| format!("{error:#}"));
                output::print_protected_status(
                    &snapshot,
                    options.output.json,
                    options.filter.risk,
                    lang,
                    &output::ProtectionMetadata {
                        microphone: microphone.as_ref().ok(),
                        microphone_error: microphone_error.as_deref(),
                        camera: camera.as_ref().ok(),
                        camera_error: camera_error.as_deref(),
                    },
                )?;
            }
            #[cfg(not(windows))]
            output::print_status(&snapshot, options.output.json, options.filter.risk, lang)?;
            Ok(code)
        }
        Command::Watch(options) => {
            #[cfg(windows)]
            miccamwatch::platform::resume_requested_microphone_protection()?;
            let monitor = PlatformMonitor::new(policy.clone())?;
            let defensive_kill = if options.no_kill {
                false
            } else if options.kill_unauthorized {
                true
            } else {
                policy.action == DefensiveAction::Kill
            };
            #[cfg(windows)]
            let notify = options.notify
                && settings.notifications_enabled
                && !settings.notifications_paused();
            #[cfg(unix)]
            let notify = options.notify;
            watcher::watch(
                &monitor,
                &options.filter,
                options.output.json,
                Duration::from_millis(options.interval),
                notify,
                options.log.as_deref(),
                options.eventlog,
                lang,
                options.sound || settings.sound_enabled,
                defensive_kill,
                settings.history_enabled,
            )?;
            Ok(0)
        }
        Command::Devices(options) => {
            let monitor = PlatformMonitor::new(policy.clone())?;
            output::print_devices(&monitor.devices()?, options.json, lang)?;
            Ok(0)
        }
        Command::Explain(options) => {
            let monitor = PlatformMonitor::new(policy.clone())?;
            let mut snapshot = monitor.snapshot(CaptureScope::default())?;
            snapshot
                .accesses
                .retain(|access| access.pid == Some(options.pid));
            let unavailable = snapshot
                .collectors
                .iter()
                .any(|health| health.state == CollectorState::Unavailable);
            let missing = snapshot.accesses.is_empty();
            output::print_explanation(&snapshot, options.output.json, None, lang)?;
            Ok(if cfg!(not(windows)) && unavailable {
                2
            } else {
                u8::from(missing)
            })
        }
        Command::Update => {
            updater::update()?;
            Ok(0)
        }
        Command::Doctor(options) => {
            let monitor = PlatformMonitor::new(policy)?;
            let checks = monitor.doctor();
            #[cfg(not(windows))]
            let unavailable = checks
                .iter()
                .any(|check| check.status == DiagnosticStatus::Error);
            output::print_doctor(&checks, options.json, lang)?;
            #[cfg(not(windows))]
            if unavailable {
                return Ok(2);
            }
            Ok(0)
        }
        Command::Mute(opts) => {
            let monitor = PlatformMonitor::new(policy)?;
            if opts.status {
                print_microphone_status(&monitor, lang)?;
                return Ok(0);
            }
            let operation = if opts.toggle {
                monitor.toggle_microphone_mute().map(|_| ())
            } else {
                monitor.set_microphone_mute(true).map(|_| ())
            };
            let observation = print_microphone_status(&monitor, lang);
            operation?;
            observation?;
            Ok(0)
        }
        Command::Unmute => {
            let monitor = PlatformMonitor::new(policy)?;
            let operation = monitor.set_microphone_mute(false);
            let observation = print_microphone_status(&monitor, lang);
            operation?;
            observation?;
            Ok(0)
        }
        Command::Top => {
            tui::run_tui(policy, lang)?;
            Ok(0)
        }
        Command::Tray { command, .. } => match command.unwrap_or(TrayCommand::Run) {
            TrayCommand::Run => {
                #[cfg(unix)]
                let monitor = PlatformMonitor::new(policy.clone())?;
                #[cfg(windows)]
                tray::run_tray(policy, lang, settings, cli.config.is_some(), false)?;
                #[cfg(unix)]
                tray::run_tray(
                    monitor,
                    policy,
                    lang,
                    settings,
                    cli.config.is_some(),
                    tray_eventlog,
                    false,
                )?;
                Ok(0)
            }
            TrayCommand::Open => {
                #[cfg(unix)]
                let monitor = PlatformMonitor::new(policy.clone())?;
                #[cfg(windows)]
                tray::run_tray(policy, lang, settings, cli.config.is_some(), true)?;
                #[cfg(unix)]
                tray::run_tray(
                    monitor,
                    policy,
                    lang,
                    settings,
                    cli.config.is_some(),
                    tray_eventlog,
                    true,
                )?;
                Ok(0)
            }
            TrayCommand::Stop => {
                let stopped = tray::stop_running()?;
                println!(
                    "{}",
                    if stopped {
                        "Tray stopped."
                    } else {
                        "Tray is not running."
                    }
                );
                Ok(u8::from(!stopped))
            }
            TrayCommand::Status => {
                let running = tray::is_running();
                println!("{}", if running { "running" } else { "stopped" });
                Ok(u8::from(!running))
            }
        },
        #[cfg(windows)]
        Command::Camera { command } => {
            let operation: Result<()> = (|| {
                match command {
                    CameraCommand::Status => {}
                    CameraCommand::Allow { restore_legacy } => {
                        if let Some(instance_id) = restore_legacy {
                            privacy::restore_legacy_camera(&instance_id)?;
                        } else {
                            privacy::set_camera_state(privacy::CameraPrivacyState::Allowed)?;
                        }
                    }
                    CameraCommand::Block => {
                        privacy::set_camera_state(privacy::CameraPrivacyState::Blocked)?
                    }
                    CameraCommand::Toggle => {
                        privacy::toggle_camera()?;
                    }
                }
                Ok(())
            })();
            let observation = privacy::camera_observation();
            match &observation {
                Ok(status) => println!("{}", output::camera_protection_summary(lang, status)),
                Err(error) => eprintln!("{}: {error:#}", lang.unknown_protection(false)),
            }
            operation?;
            observation?;
            Ok(0)
        }
        #[cfg(windows)]
        Command::MicrophoneGuard
        | Command::CameraGuard { .. }
        | Command::UninstallWorker { .. }
        | Command::PortableReceipt => {
            unreachable!("internal command dispatched before configuration")
        }
        #[cfg(all(windows, feature = "packaged-desktop"))]
        Command::UpdateWorker { .. }
        | Command::RecoverUpdate { .. }
        | Command::RecoverMsi { .. } => {
            unreachable!("Windows maintenance dispatched before configuration")
        }
        Command::Uninstall => unreachable!("uninstall dispatched before configuration"),
        #[cfg(target_os = "macos")]
        Command::Camera { command } => {
            let state = match command {
                CameraCommand::Status => privacy::camera_state()?,
                CameraCommand::Inspect { admin, output } => {
                    let inspection = privacy::camera_inspection(admin)?;
                    if output.json {
                        println!("{}", serde_json::to_string(&inspection)?);
                    } else {
                        println!("{} — {}", inspection.state, inspection.observed_at);
                        println!("{}", inspection.detail);
                        if inspection.administrator_required {
                            println!(
                                "Read-only administrator inspection: mcw camera inspect --admin"
                            );
                        }
                    }
                    return Ok(if inspection.state == "unknown" { 2 } else { 0 });
                }
                CameraCommand::Allow => {
                    privacy::set_camera_state(privacy::CameraPrivacyState::Allowed)?;
                    privacy::camera_state()?
                }
                CameraCommand::Block => {
                    privacy::set_camera_state(privacy::CameraPrivacyState::Blocked)?;
                    privacy::camera_state()?
                }
                CameraCommand::Toggle => privacy::toggle_camera()?,
            };
            println!("{}", state.as_str());
            #[cfg(target_os = "macos")]
            println!("{}", privacy::camera_detail()?);
            Ok(0)
        }
        Command::Autostart { command } => {
            let status_query = matches!(&command, AutostartCommand::Status);
            match command {
                AutostartCommand::Status => {}
                AutostartCommand::Enable => autostart::enable()?,
                AutostartCommand::Disable => autostart::disable()?,
                #[cfg(unix)]
                AutostartCommand::Refresh => {
                    unreachable!("refresh is handled before policy loading")
                }
            }
            let state = autostart::state()?;
            println!("{}", format!("{state:?}").to_ascii_lowercase());
            Ok(u8::from(
                status_query && state == autostart::AutostartState::Disabled,
            ))
        }
        Command::Profile { profile } => {
            if let Some(profile) = profile {
                settings = Settings::update(|current| {
                    current.profile = match profile {
                        ProfileArg::Private => PrivacyProfile::Private,
                        ProfileArg::Meeting => PrivacyProfile::Meeting,
                        ProfileArg::Development => PrivacyProfile::Development,
                        ProfileArg::Balanced => PrivacyProfile::Balanced,
                    };
                })?;
            }
            println!("{}", format!("{:?}", settings.profile).to_ascii_lowercase());
            Ok(0)
        }
        Command::Notifications { command } => {
            match command {
                NotificationCommand::Status => {}
                #[cfg(target_os = "macos")]
                NotificationCommand::NativeStatus => {
                    let state = miccamwatch::notify::native_status()?;
                    println!("macos_authorization={state}");
                    println!("banner_delivery=unverified");
                    return Ok(0);
                }
                NotificationCommand::Pause { minutes } => {
                    let minutes = i64::try_from(minutes)?;
                    settings = Settings::update(|current| {
                        current.pause_notifications_until =
                            Some(chrono::Utc::now() + chrono::Duration::minutes(minutes));
                    })?;
                }
                NotificationCommand::Resume => {
                    settings =
                        Settings::update(|current| current.pause_notifications_until = None)?;
                }
                NotificationCommand::Test { detailed } => {
                    let sample = miccamwatch::model::Access {
                        key: "test:notification".into(),
                        resource: miccamwatch::model::Resource::Camera,
                        activity: miccamwatch::model::Activity::Active,
                        confidence: miccamwatch::model::Confidence::High,
                        enforcement: miccamwatch::model::EnforcementDecision::Alert,
                        application: "ktalk.exe".into(),
                        pid: Some(std::process::id()),
                        parent_pid: None,
                        parent_name: None,
                        executable: None,
                        signature: None,
                        device: None,
                        started_at: None,
                        modules: vec![],
                        evidence: vec![],
                        risk: miccamwatch::model::Risk::Expected,
                        process: None,
                    };
                    miccamwatch::notify::ensure_identity()?;
                    let (title, body) = miccamwatch::notify::content_for_test(
                        &sample,
                        miccamwatch::model::Action::Start,
                        lang,
                        detailed,
                    );
                    miccamwatch::notify::notify_message(&title, &body)?;
                    println!("{title}: {body}");
                    return Ok(0);
                }
            }
            println!(
                "{}",
                if !settings.notifications_enabled {
                    "disabled"
                } else if settings.notifications_paused() {
                    "paused"
                } else {
                    "enabled"
                }
            );
            Ok(0)
        }
        Command::LockPolicy { command } => {
            #[cfg(target_os = "macos")]
            if !matches!(command, LockPolicyCommand::Disable) {
                anyhow::bail!(
                    "macOS has no supported public session-lock signal; automatic lock actions are unavailable"
                );
            }
            match command {
                LockPolicyCommand::Status => {}
                LockPolicyCommand::Enable { microphone, camera } => {
                    #[cfg(target_os = "linux")]
                    if camera {
                        anyhow::bail!(
                            "Automatic Linux camera-on-lock is unavailable: USB controls require explicit administrator/Polkit authorization before locking; use camera block manually or lock-policy enable --microphone"
                        );
                    }
                    let both = !microphone && !camera;
                    settings = Settings::update(|current| {
                        current.mute_on_lock = microphone || both;
                        current.block_camera_on_lock = cfg!(windows) && (camera || both);
                        current.restore_on_unlock = true;
                    })?;
                }
                LockPolicyCommand::Disable => {
                    settings = Settings::update(|current| {
                        current.mute_on_lock = false;
                        current.block_camera_on_lock = false;
                    })?;
                }
            }
            println!(
                "microphone={} camera={} restore={}",
                settings.mute_on_lock, settings.block_camera_on_lock, settings.restore_on_unlock
            );
            Ok(0)
        }

        Command::History { command } => {
            match command {
                HistoryCommand::Path => println!("{}", history::path()?.display()),
                HistoryCommand::Clear => {
                    history::clear()?;
                    println!("History cleared.");
                }
            }
            Ok(0)
        }
        Command::Rules { command } => {
            let store = miccamwatch::rules::default_store_path()?;
            match command {
                RulesCommand::Capabilities(output) => {
                    let report = miccamwatch::rules::capabilities();
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&report)?);
                    } else {
                        println!("Platform: {}", report.platform);
                        println!("Mechanism: {}", report.mechanism);
                        println!(
                            "Packaged per-app blocking: {}",
                            if report.packaged_per_app_supported {
                                "yes"
                            } else {
                                "no"
                            }
                        );
                        println!(
                            "Classic Win32/unpackaged per-app blocking: {}",
                            if report.unpackaged_per_app_supported {
                                "yes"
                            } else {
                                "no"
                            }
                        );
                        println!(
                            "Global microphone: {}",
                            report
                                .microphone_global_state
                                .as_deref()
                                .unwrap_or("unknown")
                        );
                        println!(
                            "Global camera: {}",
                            report.camera_global_state.as_deref().unwrap_or("unknown")
                        );
                        for lim in &report.limitations {
                            println!("Note: {lim}");
                        }
                    }
                    Ok(0)
                }
                RulesCommand::Apps(output) => {
                    let apps = miccamwatch::rules::discover_apps();
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&apps)?);
                    } else if apps.is_empty() {
                        println!("No individually controllable apps discovered on this platform.");
                    } else {
                        for entry in &apps {
                            println!(
                                "{}  [{}]  mic={}  cam={}",
                                entry.app.display_name,
                                entry.app.id,
                                entry.microphone_consent.as_deref().unwrap_or("-"),
                                entry.camera_consent.as_deref().unwrap_or("-"),
                            );
                        }
                    }
                    Ok(0)
                }
                RulesCommand::List(output) => {
                    let overview = miccamwatch::rules::overview(&store)?;
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&overview)?);
                    } else if overview.rules.is_empty() {
                        println!("No per-app rules configured.");
                    } else {
                        for rule in &overview.rules {
                            let exp = rule
                                .expires_at
                                .map(|t| format!(" expires={}", t.to_rfc3339()))
                                .unwrap_or_default();
                            println!(
                                "{}  {} [{}]  resource={}  effective={:?}{exp}",
                                rule.id,
                                rule.app.display_name,
                                rule.app.id,
                                rule.resource.wire_name(),
                                rule.effective,
                            );
                        }
                    }
                    Ok(0)
                }
                RulesCommand::Block {
                    app,
                    resource,
                    duration,
                    output,
                } => {
                    let res = miccamwatch::rules::RuleResource::from_wire(&resource)?;
                    let discovered = miccamwatch::rules::discover_apps();
                    let identity = miccamwatch::rules::resolve_app(&app, &discovered)?;
                    let rule = miccamwatch::rules::block_app(
                        &store,
                        identity,
                        res,
                        duration,
                        miccamwatch::rules::RuleOrigin::Cli,
                    )?;
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&rule)?);
                    } else {
                        println!(
                            "{}: {} ({}) -> {:?}",
                            rule.id,
                            rule.app.display_name,
                            rule.resource.wire_name(),
                            rule.effective
                        );
                        if let Some(detail) = &rule.detail {
                            println!("Note: {detail}");
                        }
                    }
                    Ok(u8::from(!matches!(
                        rule.effective,
                        miccamwatch::rules::EffectiveState::Applied
                            | miccamwatch::rules::EffectiveState::Partial
                    )))
                }
                RulesCommand::Remove { id, output } => {
                    let removed = miccamwatch::rules::remove_rule(&store, &id)?;
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&removed)?);
                    } else if let Some(rule) = &removed {
                        println!(
                            "Removed {} ({} / {}) — {}",
                            rule.id,
                            rule.app.display_name,
                            rule.resource.wire_name(),
                            if rule.owns_any_write() {
                                "owned native state restored"
                            } else {
                                "no owned native change to revert"
                            }
                        );
                    } else {
                        println!("No rule found with id '{id}'.");
                    }
                    Ok(u8::from(removed.is_none()))
                }
                RulesCommand::Expire(output) => {
                    let expired = miccamwatch::rules::expire_due(&store, chrono::Utc::now())?;
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&expired)?);
                    } else {
                        println!("Expired {} rule(s).", expired.len());
                    }
                    Ok(0)
                }
            }
        }
        Command::Network(output) => {
            let monitor = PlatformMonitor::new(policy.clone())?;
            let snapshot = monitor.snapshot(CaptureScope::default())?;
            let report = miccamwatch::network_correlation::correlate_active(
                &snapshot.accesses,
                settings.network_correlation_enabled,
            );
            if output.json {
                println!("{}", serde_json::to_string_pretty(&report)?);
            } else if !report.enabled {
                println!("Network correlation is disabled (opt-in in Settings).");
                println!("Note: {}", report.disclaimer);
            } else {
                println!("Mechanism: {}", report.mechanism);
                println!("Note: {}", report.disclaimer);
                if report.processes.is_empty() {
                    println!("No confirmed active mic/cam processes right now.");
                } else {
                    for p in &report.processes {
                        let summary = match &p.sockets {
                            Some(s) => format!(
                                "tcp_est={} tcp_listen={} udp={} remote_endpoints={}",
                                s.tcp_established,
                                s.tcp_listening,
                                s.udp_sockets,
                                s.remote_endpoints
                            ),
                            None => "unavailable".to_owned(),
                        };
                        println!(
                            "{} (PID {}) [{}] — {} ({})",
                            p.friendly_name,
                            p.pid,
                            p.resources.join(","),
                            p.status,
                            summary
                        );
                    }
                }
            }
            Ok(0)
        }
        Command::Busy(output) => {
            let monitor = PlatformMonitor::new(policy.clone())?;
            let snapshot = monitor.snapshot(CaptureScope::default())?;
            let active: Vec<_> = snapshot
                .accesses
                .iter()
                .filter(|a| a.activity == miccamwatch::model::Activity::Active)
                .collect();
            let ready: Vec<_> = snapshot
                .accesses
                .iter()
                .filter(|a| a.activity == miccamwatch::model::Activity::Ready)
                .collect();
            if output.json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "active": active.iter().map(|a| serde_json::json!({
                            "resource": a.resource.wire_name(),
                            "application": a.application,
                            "friendly_name": miccamwatch::app_names::friendly_app_name(&a.application),
                            "pid": a.pid,
                            "device": a.device,
                            "confidence": a.confidence,
                        })).collect::<Vec<_>>(),
                        "ready": ready.iter().map(|a| serde_json::json!({
                            "resource": a.resource.wire_name(),
                            "application": a.application,
                            "friendly_name": miccamwatch::app_names::friendly_app_name(&a.application),
                            "pid": a.pid,
                            "device": a.device,
                        })).collect::<Vec<_>>(),
                        "observation_gaps": snapshot.observation_gaps,
                    }))?
                );
            } else {
                println!("Active confirmed: {}", active.len());
                for a in &active {
                    println!(
                        "  - [{}] {} (PID {}) device={}",
                        a.resource.wire_name(),
                        miccamwatch::app_names::friendly_app_name(&a.application),
                        a.pid.map(|p| p.to_string()).unwrap_or_else(|| "?".into()),
                        a.device.as_deref().unwrap_or("—")
                    );
                }
                println!("Ready / unconfirmed: {}", ready.len());
                if !snapshot.observation_gaps.is_empty() {
                    println!("Observation gaps: {:?}", snapshot.observation_gaps);
                }
            }
            Ok(0)
        }
        Command::PrivacyLock { command } => {
            use miccamwatch::frontends::cli::PrivacyLockCommand;
            match command {
                PrivacyLockCommand::Status(output) => {
                    let rules_caps = miccamwatch::rules::capabilities();
                    let report = miccamwatch::privacy_lock::status(&policy, &settings)?;
                    let summary = serde_json::json!({
                        "manual_lock": report,
                        "microphone_mute_state": report.microphone_mute_state,
                        "microphone_scope": report.microphone_scope,
                        "camera_blocked_by_mcw": report.camera_protected.then_some(true).or(report.camera_service_active),
                        "camera_needs_reactivation": report.camera_needs_reactivation,
                        "os_global_microphone_consent": rules_caps.microphone_global_state,
                        "os_global_camera_consent": rules_caps.camera_global_state,
                        "session_lock_policy": report.session_lock_policy,
                        "note": "Software microphone mute is NOT an access denial. Coordinated lock status never claims a total hardware block unless confirmed per resource."
                    });
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&summary)?);
                    } else {
                        println!(
                            "Manual coordinated lock: {} (active={}, gen={})",
                            report.effective.as_str(),
                            report.active,
                            report.generation
                        );
                        println!(
                            "Microphone SDK mute: {} (not an access denial)",
                            report.microphone_mute_state
                        );
                        println!(
                            "Camera MCW block: {} (needs_reactivation={})",
                            report.camera_state, report.camera_needs_reactivation
                        );
                        println!(
                            "OS global mic consent: {}",
                            rules_caps
                                .microphone_global_state
                                .as_deref()
                                .unwrap_or("unknown")
                        );
                        println!(
                            "OS global camera consent: {}",
                            rules_caps
                                .camera_global_state
                                .as_deref()
                                .unwrap_or("unknown")
                        );
                        println!(
                            "Session lock policy: mic={} cam={} restore={}",
                            settings.mute_on_lock,
                            settings.block_camera_on_lock,
                            settings.restore_on_unlock
                        );
                    }
                    Ok(0)
                }
                PrivacyLockCommand::Enable(output) => {
                    let report = miccamwatch::privacy_lock::execute(
                        &policy, &settings, true, None, "cli", None,
                    )?;
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&report)?);
                    } else {
                        println!(
                            "Manual coordinated lock: {} (mic={}, cam={})",
                            report.effective.as_str(),
                            report.microphone_mute_state,
                            report.camera_state
                        );
                        for note in &report.notes {
                            println!("  - {note}");
                        }
                    }
                    Ok(
                        if matches!(
                            report.effective,
                            miccamwatch::privacy_lock::ManualLockState::Failed
                        ) {
                            1
                        } else {
                            0
                        },
                    )
                }
                PrivacyLockCommand::Disable(output) => {
                    let report = miccamwatch::privacy_lock::execute(
                        &policy, &settings, false, None, "cli", None,
                    )?;
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&report)?);
                    } else {
                        println!(
                            "Manual coordinated lock disabled: {} (restored_mic={}, restored_cam={})",
                            report.effective.as_str(),
                            report.restored_microphone,
                            report.restored_camera
                        );
                        for note in &report.notes {
                            println!("  - {note}");
                        }
                    }
                    Ok(0)
                }
            }
        }
        Command::Favorites { command } => {
            use miccamwatch::frontends::cli::FavoritesCommand;
            match command {
                FavoritesCommand::List(output) => {
                    let prefs = miccamwatch::m2_store::load()?;
                    let overview = miccamwatch::rules::overview_default().ok();
                    let entries = miccamwatch::m2_store::enrich_favorites(
                        &prefs.favorites,
                        overview.as_ref().map_or(&[], |o| o.apps.as_slice()),
                        overview.as_ref().map_or(&[], |o| o.rules.as_slice()),
                    );
                    if output.json {
                        println!("{}", serde_json::to_string_pretty(&entries)?);
                    } else if entries.is_empty() {
                        println!("No favorite applications configured.");
                    } else {
                        for entry in &entries {
                            println!(
                                "{} [{}] — {:?} (controllable={})",
                                entry.app.display_name,
                                entry.app.id,
                                entry.availability,
                                entry.controllable
                            );
                        }
                    }
                    Ok(0)
                }
                FavoritesCommand::Add {
                    id,
                    name,
                    kind,
                    output,
                } => {
                    let parsed_kind: miccamwatch::rules::AppIdentityKind =
                        serde_json::from_value(serde_json::Value::String(kind))?;
                    let identity = miccamwatch::rules::AppIdentity {
                        kind: parsed_kind,
                        id,
                        display_name: name,
                    };
                    let mut added = false;
                    miccamwatch::m2_store::update_checked(|p| {
                        added = p.add_favorite(identity)?;
                        Ok(())
                    })?;
                    if output.json {
                        println!("{}", serde_json::json!({ "added": added }));
                    } else {
                        println!(
                            "{}",
                            if added {
                                "Favorite added."
                            } else {
                                "Already a favorite."
                            }
                        );
                    }
                    Ok(0)
                }
                FavoritesCommand::Remove { id, output } => {
                    let mut removed = false;
                    miccamwatch::m2_store::update_checked(|p| {
                        removed = p.remove_favorite(&id);
                        Ok(())
                    })?;
                    if output.json {
                        println!("{}", serde_json::json!({ "removed": removed }));
                    } else {
                        println!(
                            "{}",
                            if removed {
                                "Favorite removed."
                            } else {
                                "Favorite not found."
                            }
                        );
                    }
                    Ok(0)
                }
            }
        }
        Command::Config { command } => {
            match command {
                ConfigCommand::Validate => {
                    if cli.config.is_none() && !default_policy.exists() {
                        anyhow::bail!(
                            "no policy found; pass --config <PATH> or create {}",
                            default_policy.display()
                        );
                    }
                    println!("Policy configuration is valid.");
                }
                ConfigCommand::Path => println!("{}", default_policy.display()),
                ConfigCommand::SettingsPath => {
                    println!("{}", settings::settings_path()?.display())
                }
            }
            Ok(0)
        }
        #[cfg(target_os = "linux")]
        Command::Camera { command } => {
            let state = match command {
                CameraCommand::Status => privacy::camera_state()?,
                CameraCommand::Allow => {
                    privacy::set_camera_state(privacy::CameraPrivacyState::Allowed)?;
                    privacy::camera_state()?
                }
                CameraCommand::Block => {
                    privacy::set_camera_state(privacy::CameraPrivacyState::Blocked)?;
                    privacy::camera_state()?
                }
                CameraCommand::Toggle => privacy::toggle_camera_state()?,
            };
            println!(
                "{}",
                match state {
                    privacy::CameraPrivacyState::Allowed => "allowed",
                    privacy::CameraPrivacyState::Blocked => "blocked",
                    privacy::CameraPrivacyState::SystemManaged => "system_managed",
                }
            );
            println!("{}", privacy::camera_detail()?);
            Ok(0)
        }
    }
}

fn print_microphone_status(monitor: &PlatformMonitor, lang: Language) -> Result<()> {
    #[cfg(windows)]
    {
        println!(
            "{}",
            output::microphone_protection_summary(lang, &monitor.microphone_protection_status()?)
        );
        println!("{}", lang.protection_limit());
    }
    #[cfg(not(windows))]
    println!(
        "{}",
        microphone_message(lang, monitor.microphone_mute_state()?)
    );
    Ok(())
}

#[cfg(not(windows))]
fn microphone_message(lang: Language, state: MicrophoneMuteState) -> String {
    #[cfg(unix)]
    {
        let scope = match lang {
            Language::En => [
                "PipeWire session sources only",
                "writable CoreAudio inputs only",
            ],
            Language::Fr => [
                "sources de session PipeWire uniquement",
                "entrées CoreAudio modifiables uniquement",
            ],
            Language::De => [
                "nur PipeWire-Sitzungsquellen",
                "nur schreibbare CoreAudio-Eingänge",
            ],
            Language::Es => [
                "solo fuentes de sesión PipeWire",
                "solo entradas CoreAudio modificables",
            ],
            Language::Ja => [
                "PipeWire セッションソースのみ",
                "書き込み可能な CoreAudio 入力のみ",
            ],
            Language::Zh => ["仅 PipeWire 会话源", "仅可写 CoreAudio 输入"],
            Language::Ru => [
                "только источники сеанса PipeWire",
                "только доступные для записи входы CoreAudio",
            ],
        };
        format!(
            "{} ({})",
            lang.microphone_status(state),
            scope[usize::from(cfg!(target_os = "macos"))]
        )
    }
}

fn status_exit_code(has_access: bool, collectors: &[CollectorHealth]) -> u8 {
    if collectors.iter().any(|health| {
        health.state == CollectorState::Unavailable
            || (cfg!(not(windows)) && health.state == CollectorState::Degraded)
    }) {
        2
    } else {
        u8::from(has_access)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn status_reports_unavailable_collector_instead_of_false_all_clear() {
        let failed = CollectorHealth {
            collector: "wasapi",
            state: CollectorState::Unavailable,
            detail: Some("capture unavailable".into()),
        };
        assert_eq!(status_exit_code(false, std::slice::from_ref(&failed)), 2);
        assert_eq!(status_exit_code(true, &[failed]), 2);
        assert_eq!(status_exit_code(false, &[]), 0);
        assert_eq!(status_exit_code(true, &[]), 1);
        #[cfg(not(windows))]
        assert_eq!(
            status_exit_code(
                false,
                &[CollectorHealth {
                    collector: "pipewire_video",
                    state: CollectorState::Degraded,
                    detail: Some("direct V4L2 streaming cannot be confirmed".into()),
                }]
            ),
            2
        );
    }
}
