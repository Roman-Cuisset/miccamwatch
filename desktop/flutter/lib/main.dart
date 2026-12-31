import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';

import 'labels.dart';
import 'commands.dart';
import 'snapshot.dart' as wire;
import 'preferences.dart';
import 'preferences_model.dart';
import 'consultation.dart';
import 'consultation_model.dart';
import 'consultation_panels.dart';
import 'ui_qualification.dart';
import 'tools_panels.dart';
import 'tools_model.dart';
import 'session_panel.dart';
import 'app_names.dart';
import 'm2_panels.dart';
import 'm3_panels.dart';
import 'observation_view.dart';
import 'perf_diagnostics.dart';
import 'rules_panel.dart';
import 'theme/design_tokens.dart';
import 'theme/mcw_theme.dart';
import 'theme/mcw_components.dart';

final _started = Stopwatch()..start();
Future<void> _output = Future<void>.value();

void emit(Map<String, Object> event) {
  _output = _output.then((_) async {
    stdout.writeln(jsonEncode({'protocol_version': wire.protocolVersion, ...event}));
    await stdout.flush();
  }).catchError((Object _) {});
}

Future<void> sendCommand(Map<String, dynamic> event) {
  final sent = _output.then((_) async {
    stdout.writeln(jsonEncode(event));
    await stdout.flush();
  });
  _output = sent.catchError((Object _) {});
  return sent;
}

void timing(String stage) =>
    emit({'type': 'timing', 'stage': stage, 'elapsed_ms': _started.elapsedMilliseconds});

void main(List<String> arguments) {
  timing('dart_started');
  WidgetsFlutterBinding.ensureInitialized();
  var theme = Platform.environment['MCW_DESKTOP_THEME'] ?? 'system';
  for (var i = 0; i < arguments.length; i++) {
    if (arguments[i].startsWith('--theme=')) {
      theme = arguments[i].substring('--theme='.length);
    } else if (arguments[i] == '--theme' && i + 1 < arguments.length) {
      theme = arguments[++i];
    }
  }
  runApp(MicCamWatchApp(
    initialTheme: desktopThemes.contains(theme) ? theme : 'system',
    windowsAppsDark: arguments.contains('--windows-apps-dark')
        ? true
        : arguments.contains('--windows-apps-light')
            ? false
            : null,
  ));
  WidgetsBinding.instance.addPostFrameCallback((_) => timing('first_frame'));
}

/// Thin facade delegating to [McwColors] (single source of truth).
class Palette {
  const Palette(this.dark);
  final bool dark;
  McwColors get _c => dark ? McwColors.darkPalette : McwColors.light;
  Color get background => _c.background;
  Color get card => _c.surface;
  Color get text => _c.textPrimary;
  Color get secondary => _c.textSecondary;
  Color get border => _c.border;
  Color get accent => _c.accent;
  Color get tint => _c.accentTint;
  Color get warning => _c.warning;
  Color get warningTint => _c.warningTint;
  Color get danger => _c.active;
  Color get dangerTint => _c.activeTint;
  TextStyle type(double size, {bool muted = false, bool bold = false}) => TextStyle(
    fontSize: size,
    height: 1.35,
    color: muted ? _c.textSecondary : _c.textPrimary,
    fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
  );
}

enum AppPage {
  overview,
  controls,
  history,
  settings,
  diagnostics,
  about;

  IconData get icon => switch (this) {
    overview => Icons.shield_outlined,
    controls => Icons.tune_outlined,
    history => Icons.history_outlined,
    settings => Icons.settings_outlined,
    diagnostics => Icons.monitor_heart_outlined,
    about => Icons.info_outline,
  };
}

enum _SettingsTab { all, appearance, alerts, startup, updates, advanced }

class MicCamWatchApp extends StatefulWidget {
  const MicCamWatchApp({
    super.key,
    this.dark,
    this.initialTheme = 'system',
    this.windowsAppsDark,
    this.inputStream,
    this.sendCommandOverride,
    this.onTransportDone,
  });
  final bool? dark;
  final String initialTheme;
  final bool? windowsAppsDark;
  final Stream<List<int>>? inputStream;
  final Future<void> Function(Map<String, dynamic>)? sendCommandOverride;
  final VoidCallback? onTransportDone;
  @override
  State<MicCamWatchApp> createState() => _MicCamWatchAppState();
}

class _MicCamWatchAppState extends State<MicCamWatchApp> with WidgetsBindingObserver {
  final session = wire.SnapshotSession(
    onInvalidFrame: UiQualification.enabled
        ? (error) => stderr.writeln('MCW_FLUTTER_FRAME_REJECTED ${jsonEncode({
              'reason': error is FormatException ? error.message : error.runtimeType.toString(),
            })}')
        : null,
    onDecoded: (bytes, decodeUs) {
      if (PerfDiagnostics.instance.active) {
        PerfDiagnostics.instance.recordSnapshotDecode(bytes: bytes, decodeUs: decodeUs);
      }
    },
  );
  late final wire.SnapshotInput input;
  late final MicrophoneCommandClient microphoneCommands;
  late final PreferenceCommandClient preferenceCommands;
  late final ConsultationClient consultation;
  late final Timer clock;
  UiQualification? qualification;
  late String themeMode =
      widget.dark == null ? widget.initialTheme : (widget.dark! ? 'dark' : 'light');
  late bool? windowsAppsDark = widget.windowsAppsDark;
  bool _explicitThemeChanged = false;
  ({String theme, bool advanced, String lastPage, bool onboardingSeen})? _optimisticAppearance;
  ({String theme, bool advanced, String lastPage, bool onboardingSeen})? _queuedAppearance;
  ThemeSwitchTrace? _queuedThemeTrace;
  bool? _lastPlatformDark;
  Object? _lastNonLiveSignature;
  bool _activeScrollViewport = false;
  bool _deferredSnapshotRebuild = false;
  Timer? _deferredRebuildTimer;
  bool _sidebarCollapsed = false;
  bool _windowMaximized = false;
  _SettingsTab _settingsTab = _SettingsTab.all;
  bool get dark =>
      themeMode == 'dark' ||
      (themeMode == 'system' &&
          (windowsAppsDark ??
              (WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                  Brightness.dark)));
  bool advanced = false;
  bool restoredPage = false;
  AppPage? pendingPage;
  String settingsSearch = '';
  String? languageOverride;
  String viewResource = 'all';
  int viewMinimumRisk = 0;
  bool viewIncludeReady = true;
  AppPage page = AppPage.overview;
  bool ready = false;
  bool receivedTiming = false;
  bool autostartVisited = false;
  bool closing = false;
  bool updateCheckFailed = false;
  bool historyVisited = false;
  String? overviewControlsSession;
  String? _frameMode;
  final Map<String, Uint8List?> _appIcons = {};
  final Set<String> _pendingIcons = {};

  String? _cachedLocale;
  Labels? _cachedLabels;
  Map<AppPage, String>? _cachedTitles;
  Map<AppPage, String>? _cachedSubtitles;

  Labels _labelsFor(String locale) {
    if (_cachedLocale != locale || _cachedLabels == null) {
      final l = Labels(locale);
      _cachedLocale = locale;
      _cachedLabels = l;
      _cachedTitles = {for (final destination in AppPage.values) destination: l[destination.name]};
      _cachedSubtitles = {
        AppPage.overview: l['overviewSubtitle'],
        AppPage.controls: l['controlsSubtitle'],
        AppPage.history: l['historySubtitle'],
        AppPage.settings: l['settingsSubtitle'],
        AppPage.diagnostics: l['diagnosticsSubtitle'],
        AppPage.about: l['aboutSubtitle'],
      };
    }
    return _cachedLabels!;
  }

  bool _hasMissingAppIcons(List<Map<String, dynamic>> accesses) {
    if (!consultation.canRequest || page != AppPage.overview) return false;
    for (final access in accesses) {
      final exe = access['executable'];
      if (exe is String && exe.isNotEmpty && !_appIcons.containsKey(exe) && !_pendingIcons.contains(exe)) {
        return true;
      }
    }
    return false;
  }

  void _ensureAppIcons(List<Map<String, dynamic>> accesses) {
    if (!consultation.canRequest || page != AppPage.overview) return;
    final missing = <String>[];
    for (final access in accesses) {
      final exe = access['executable'];
      if (exe is String && exe.isNotEmpty && !_appIcons.containsKey(exe) && !_pendingIcons.contains(exe)) {
        missing.add(exe);
        _pendingIcons.add(exe);
        if (missing.length >= 8) break;
      }
    }
    if (missing.isEmpty) return;
    unawaited(() async {
      try {
        final report = await consultation.requestTools(ToolsRequest.appIcons(missing));
        final raw = report.data?['icons'];
        var updated = false;
        if (mounted) {
          for (final path in missing) {
            final b64 = raw is Map ? raw[path] : null;
            if (b64 is String && b64.isNotEmpty) {
              try {
                _appIcons[path] = base64Decode(b64);
                updated = true;
              } catch (_) {
                _appIcons[path] = null;
              }
            } else {
              _appIcons[path] = null;
            }
          }
          if (updated) setState(() {});
        }
      } catch (_) {
        for (final path in missing) {
          _appIcons[path] = null;
        }
      } finally {
        _pendingIcons.removeAll(missing);
      }
    }());
  }

  static const window = MethodChannel('miccamwatch/window');
  static const _repoUrl = 'https://github.com/Roman-Cuisset/miccamwatch';
  static final ThemeData _lightTheme = buildMcwTheme(false);
  static final ThemeData _darkTheme = buildMcwTheme(true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PerfDiagnostics.instance.maybeAutoStart();
    _lastPlatformDark = dark;
    if (Platform.isWindows) {
      window.setMethodCallHandler((call) async {
        if (call.method == 'systemAppsDark' && call.arguments is bool) {
          _systemThemeChanged(call.arguments as bool);
        } else if (call.method == 'windowMaximized' && call.arguments is bool) {
          if (mounted && _windowMaximized != call.arguments) {
            setState(() => _windowMaximized = call.arguments as bool);
          }
        }
      });
      unawaited(_syncWindowMaximized());
    }
    final sender = widget.sendCommandOverride ?? sendCommand;
    microphoneCommands = MicrophoneCommandClient(send: sender);
    preferenceCommands = PreferenceCommandClient(send: sender);
    consultation = ConsultationClient(send: sender);
    session.addListener(_changed);
    clock = Timer.periodic(const Duration(seconds: 1), (_) => session.tick());
    input = wire.SnapshotInput(
      widget.inputStream ?? stdin,
      session,
      onSnapshot: () {
        if (!receivedTiming && (session.sequence ?? 0) > 0) {
          receivedTiming = true;
          if (widget.sendCommandOverride == null) timing('snapshot_received');
        }
      },
      onDone: widget.onTransportDone ?? _close,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _frameTheme());
    if (UiQualification.enabled) {
      qualification = UiQualification(
        queries: consultation,
        preferences: preferenceCommands,
        live: () => ready && session.transportLive,
        closing: () => closing || !mounted,
        observedPids: () => (session.snapshot?.accesses ?? const <Map<String, dynamic>>[])
            .map((access) => access['pid'])
            .whereType<int>()
            .where((pid) => pid > 1)
            .toSet()
            .toList(),
        describe: () => {
          'locale': session.snapshot?.locale,
          'interface_locale': languageOverride ?? session.snapshot?.locale ?? 'en',
          'platform': session.snapshot?.engine['platform'],
          'engine_state': session.snapshot?.engine['state'],
          'mode': session.snapshot?.engine['mode'],
          'sequence': session.sequence,
          'observation_fresh': session.isLive,
          'transport_live': session.transportLive,
          'page': page.name,
          'theme': dark ? 'dark' : 'light',
          'view_resource': viewResource,
          'view_minimum_risk': viewMinimumRisk,
          'view_include_ready': viewIncludeReady,
        },
      );
      unawaited(qualification!.run());
    }
  }

  Future<void> _syncWindowMaximized() async {
    try {
      final result = await window.invokeMethod<bool>('isMaximized');
      if (mounted && result != null && result != _windowMaximized) {
        setState(() => _windowMaximized = result);
      }
    } on PlatformException {
      /* Non-fatal outside live runner. */
    } on MissingPluginException {
      /* Non-fatal in widget tests. */
    }
  }

  Future<void> _windowAction(String method) async {
    try {
      await window.invokeMethod<void>(method);
    } on PlatformException {
      /* Non-fatal. */
    } on MissingPluginException {
      /* Non-fatal in widget tests. */
    }
  }

  void _changed() {
    if (!mounted || closing) return;
    final snapshot = session.snapshot;
    if (snapshot != null) {
      PerfDiagnostics.instance.updateContext(
        engineVersion: snapshot.engine['version'] as String?,
        platform: snapshot.engine['platform'] as String?,
        engineMode: snapshot.engine['mode'] as String?,
      );
    }
    microphoneCommands.update(
      snapshot?.controls ?? const <String, dynamic>{},
      session.sequence ?? 0,
      session.transportLive,
    );
    preferenceCommands.update(
      snapshot?.preferences ?? const PreferenceView.unavailable(),
      snapshot?.controls['session'] as String? ?? '',
      session.sequence ?? 0,
      session.transportLive,
    );
    PerfDiagnostics.instance.observePreferenceOutcome(
      commandId: preferenceCommands.pendingId ?? snapshot?.preferences.command?.id,
      state: preferenceCommands.state,
      pending: preferenceCommands.pending,
    );
    consultation.update(
      snapshot?.consultation ?? const ConsultationView.unavailable(),
      snapshot?.controls['session'] as String? ?? '',
      session.sequence ?? 0,
      session.transportLive,
      operational: snapshot?.engine['mode'] == 'operational',
    );
    final previousThemeMode = themeMode;
    final previousAdvanced = advanced;
    final previousPage = page;
    final values = preferenceCommands.view?.values;
    final appearance = values?.desktopAppearance;
    if (values != null && appearance == null) advanced = true;
    if (appearance != null) {
      final previouslyDark = dark;
      if (!preferenceCommands.pending) {
        if (_queuedAppearance != null &&
            preferenceCommands.canChange(PreferenceKey.desktopAppearance)) {
          final queued = _queuedAppearance!;
          final queuedTrace = _queuedThemeTrace;
          _queuedAppearance = null;
          _queuedThemeTrace = null;
          _optimisticAppearance = queued;
          final sent = preferenceCommands.request(PreferenceKey.desktopAppearance, queued);
          final commandId = preferenceCommands.pendingId;
          if (queuedTrace != null) {
            unawaited(sent.whenComplete(() {
              PerfDiagnostics.instance.markThemeIpcSent(queuedTrace, commandId: commandId);
            }));
          } else {
            unawaited(sent);
          }
        } else {
          // Reconcile local optimistic state with authoritative persisted state
          // (confirms success and cleanly rolls back failed/rejected writes).
          _optimisticAppearance = null;
          if (snapshot?.engine['mode'] == 'operational' ||
              widget.initialTheme == 'system' ||
              _explicitThemeChanged) {
            themeMode = appearance.theme;
          }
          advanced = appearance.advanced;
          if (!advanced && _settingsTab == _SettingsTab.advanced) {
            _settingsTab = _SettingsTab.all;
          }
        }
      }
      if (!restoredPage) {
        restoredPage = true;
        final savedPage = AppPage.values.byName(appearance.lastPage);
        page = pendingPage ?? (_pageAvailable(savedPage) ? savedPage : AppPage.overview);
      }
      if (previouslyDark != dark || (Platform.isMacOS && _frameMode != themeMode)) {
        _scheduleFrameTheme();
      }
      _savePage();
      _loadCurrentPage();
    }
    if (ready &&
        (page == AppPage.history || page == AppPage.settings || page == AppPage.about)) {
      final sig = (
        session.state,
        session.error,
        session.transportLive,
        session.sequence == 0,
        snapshot?.locale,
        snapshot?.engine['version'],
        snapshot?.engine['state'],
        snapshot?.engine['mode'],
        snapshot?.engine['platform'],
        themeMode,
        dark,
        advanced,
        preferenceCommands.pending,
        preferenceCommands.state,
        preferenceCommands.view?.writable,
        preferenceCommands.view?.values?.monochromeIcons,
        preferenceCommands.view?.values?.desktopAppearance?.onboardingSeen,
      );
      if (sig == _lastNonLiveSignature) return;
      _lastNonLiveSignature = sig;
    } else {
      _lastNonLiveSignature = null;
    }
    // Avoid interrupting an active scroll drag/inertia frame with a full root
    // rebuild on live pages; flush immediately on ScrollEnd or after <=250ms.
    final urgentRootChange = !ready ||
        themeMode != previousThemeMode ||
        advanced != previousAdvanced ||
        page != previousPage ||
        session.error != null ||
        !session.transportLive ||
        preferenceCommands.pending;
    if (_activeScrollViewport && !urgentRootChange) {
      _deferredSnapshotRebuild = true;
      PerfDiagnostics.instance.recordDeferredScrollRebuild();
      _deferredRebuildTimer ??= Timer(
        const Duration(milliseconds: 250),
        _flushDeferredSnapshotRebuild,
      );
      return;
    }
    _deferredRebuildTimer?.cancel();
    _deferredRebuildTimer = null;
    _deferredSnapshotRebuild = false;
    setState(() {});
  }

  void _flushDeferredSnapshotRebuild() {
    _deferredRebuildTimer?.cancel();
    _deferredRebuildTimer = null;
    if (!mounted || closing || !_deferredSnapshotRebuild) return;
    _deferredSnapshotRebuild = false;
    setState(() {});
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (PerfDiagnostics.instance.active) {
      PerfDiagnostics.instance.recordScrollNotification(notification);
    }
    if (notification.metrics.axis == Axis.vertical) {
      if (notification is ScrollStartNotification) {
        _activeScrollViewport = true;
      } else if (notification is ScrollEndNotification) {
        _activeScrollViewport = false;
        if (_deferredSnapshotRebuild) {
          _flushDeferredSnapshotRebuild();
        }
      }
    }
    return false;
  }

  bool _onScrollMetricsNotification(ScrollMetricsNotification notification) {
    if (PerfDiagnostics.instance.active) {
      PerfDiagnostics.instance.recordScrollMetricsNotification(notification);
    }
    return false;
  }

  Future<void> _close() async {
    if (closing) return;
    closing = true;
    _deferredRebuildTimer?.cancel();
    _deferredRebuildTimer = null;
    clock.cancel();
    await input.close();
    await _output;
    exit(0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isWindows) {
      window.setMethodCallHandler(null);
    }
    qualification?.dispose();
    _deferredRebuildTimer?.cancel();
    _deferredRebuildTimer = null;
    clock.cancel();
    input.close();
    session.removeListener(_changed);
    session.dispose();
    microphoneCommands.dispose();
    preferenceCommands.dispose();
    consultation.dispose();
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (themeMode == 'system' && windowsAppsDark == null) {
      final currentDark = dark;
      if (_lastPlatformDark == currentDark) return;
      _lastPlatformDark = currentDark;
      setState(() {});
      _scheduleFrameTheme();
    }
  }

  void _systemThemeChanged(bool value) {
    if (!mounted || windowsAppsDark == value) return;
    windowsAppsDark = value;
    if (themeMode == 'system') {
      setState(() {});
      _scheduleFrameTheme();
    }
  }

  void _scheduleFrameTheme() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !closing) unawaited(_frameTheme());
    });
  }

  bool get _canEditAppearance {
    final reason = preferenceCommands.disabledReasonFor(PreferenceKey.desktopAppearance);
    return reason == null || reason == 'busy';
  }

  Future<void> _frameTheme() async {
    _frameMode = themeMode;
    if (Platform.isWindows || Platform.isMacOS) {
      try {
        await window.invokeMethod<void>('setTheme', Platform.isMacOS ? themeMode : dark);
      } on PlatformException {
        /* Unsupported frame styling is non-fatal. */
      } on MissingPluginException {
        /* Other runners keep their native frame. */
      }
    }
  }

  bool _pageAvailable(AppPage destination) =>
      advanced || (destination != AppPage.controls && destination != AppPage.diagnostics);

  void _selectPage(AppPage destination) {
    if (page == destination) return;
    _lastNonLiveSignature = null;
    _activeScrollViewport = false;
    _deferredRebuildTimer?.cancel();
    _deferredRebuildTimer = null;
    _deferredSnapshotRebuild = false;
    setState(() {
      page = destination;
      pendingPage = destination;
    });
    _savePage();
    _loadCurrentPage();
  }

  void _loadCurrentPage() {
    if (!ready || !consultation.canRequest) return;
    if (page != AppPage.history) historyVisited = false;
    if (page != AppPage.overview) overviewControlsSession = null;
    if (page == AppPage.overview &&
        !advanced &&
        consultation.operational &&
        consultation.session != overviewControlsSession) {
      overviewControlsSession = consultation.session;
      unawaited(_readOverviewControls());
    }
    if (page == AppPage.history && !historyVisited) {
      historyVisited = true;
      consultation.refreshHistory();
    }
    if (page == AppPage.settings && !autostartVisited) {
      autostartVisited = true;
      consultation.refreshAutostart();
    }
  }

  Future<void> _readOverviewControls() async {
    try {
      await consultation.requestTools(const ToolsRequest.controls());
    } catch (_) {
      // The card offers a new read on demand after a failed or stale result.
    }
  }

  void _savePage() {
    final destination = pendingPage;
    if (destination == null || !_canEditAppearance) {
      return;
    }
    pendingPage = null;
    _setAppearance(lastPage: destination.name);
  }

  void _setAppearance({
    String? theme,
    bool? showAdvanced,
    String? lastPage,
    bool? onboardingSeen,
  }) {
    final known = preferenceCommands.view?.values?.desktopAppearance;
    if (known == null || !_canEditAppearance) {
      return;
    }
    final trace = theme == null
        ? null
        : PerfDiagnostics.instance.beginThemeSwitch(
            fromTheme: themeMode,
            toTheme: theme,
          );
    final base = _queuedAppearance ??
        _optimisticAppearance ??
        (
          theme: known.theme,
          advanced: known.advanced,
          lastPage: known.lastPage,
          onboardingSeen: known.onboardingSeen,
        );
    final next = (
      theme: theme ?? base.theme,
      advanced: showAdvanced ?? base.advanced,
      lastPage: lastPage ?? base.lastPage,
      onboardingSeen: onboardingSeen ?? base.onboardingSeen,
    );
    _optimisticAppearance = next;
    final previouslyDark = dark;
    if (theme != null) {
      _explicitThemeChanged = true;
      themeMode = theme;
    }
    if (showAdvanced != null) {
      advanced = showAdvanced;
      if (!advanced && _settingsTab == _SettingsTab.advanced) {
        _settingsTab = _SettingsTab.all;
      }
    }
    if (previouslyDark != dark || (Platform.isMacOS && _frameMode != themeMode)) {
      _scheduleFrameTheme();
    }
    if (preferenceCommands.canChange(PreferenceKey.desktopAppearance)) {
      _queuedAppearance = null;
      _queuedThemeTrace = null;
      final sent = preferenceCommands.request(PreferenceKey.desktopAppearance, next);
      final commandId = preferenceCommands.pendingId;
      if (trace != null) {
        unawaited(sent.whenComplete(() {
          PerfDiagnostics.instance.markThemeIpcSent(trace, commandId: commandId);
        }));
      } else {
        unawaited(sent);
      }
    } else {
      // Another preference write is already in flight; keep UI non-blocking and
      // flush the latest desired appearance immediately upon completion.
      _queuedAppearance = next;
      if (trace != null) {
        _queuedThemeTrace = trace;
      }
    }
    if (trace != null) {
      PerfDiagnostics.instance.markThemeDartState(trace);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        PerfDiagnostics.instance.markThemeFirstFrame(trace);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          PerfDiagnostics.instance.markThemeStabilized(trace);
        });
      });
    }
    _lastNonLiveSignature = null;
    _deferredRebuildTimer?.cancel();
    _deferredRebuildTimer = null;
    _deferredSnapshotRebuild = false;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = dark ? McwColors.darkPalette : McwColors.light;
    final snapshot = session.snapshot;
    final locale = languageOverride ?? snapshot?.locale ?? 'en';
    final l = _labelsFor(locale);
    final sequence = snapshot?.sequence;
    if (!ready && session.transportLive && sequence != null && sequence > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!ready && mounted && session.transportLive && session.sequence == sequence) {
          ready = true;
          if (widget.sendCommandOverride != null) {
            unawaited(widget.sendCommandOverride!({
              'protocol_version': wire.protocolVersion,
              'type': 'ready',
              'sequence': sequence,
            }));
          } else {
            emit({'type': 'ready', 'sequence': sequence});
          }
          _loadCurrentPage();
        }
      });
    }
    final titles = _cachedTitles!;
    final subtitles = _cachedSubtitles!;
    final pages = AppPage.values.where(_pageAvailable);
    final canChangeAppearance = _canEditAppearance;
    final welcome = preferenceCommands.view?.values?.desktopAppearance?.onboardingSeen == false;
    final engineModeKey = snapshot?.engine['mode'] == 'read_only_development'
        ? 'readOnly'
        : snapshot?.engine['mode'] == 'controlled_development'
            ? 'controlled'
            : snapshot?.engine['mode'] == 'settings_development'
                ? 'settingsDevelopment'
                : 'hybrid';
    final showIntegratedTitleBar = Platform.isWindows;
    final versionText = snapshot?.engine['version'] as String?;

    final themeButton = Semantics(
      identifier: 'theme.toggle',
      value: l[_themeLabel(themeMode)],
      child: PopupMenuButton<String>(
        key: const ValueKey('theme.toggle'),
        enabled: canChangeAppearance,
        tooltip: l['appearanceTheme'],
        initialValue: themeMode,
        constraints: const BoxConstraints(minWidth: 150),
        icon: Icon(
          dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
          size: McwSize.iconMd,
        ),
        onSelected: (value) => _setAppearance(theme: value),
        itemBuilder: (_) => [
          for (final value in desktopThemes)
            CheckedPopupMenuItem(
              value: value,
              checked: themeMode == value,
              height: 34,
              child: Semantics(
                selected: themeMode == value,
                child: Text(l[_themeLabel(value)], style: c.body),
              ),
            ),
        ],
      ),
    );

    return MaterialApp(
      title: 'MicCamWatch',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const McwScrollBehavior(),
      themeAnimationDuration: McwDuration.none,
      theme: dark ? _darkTheme : _lightTheme,
      locale: Locale(locale),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [
        Locale('en'),
        Locale('fr'),
        Locale('de'),
        Locale('es'),
        Locale('ja'),
        Locale('zh'),
        Locale('ru'),
      ],
      home: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.home, alt: true): () =>
              _selectPage(AppPage.overview),
          const SingleActivator(LogicalKeyboardKey.keyH, alt: true): () =>
              _selectPage(AppPage.history),
          const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
              _selectPage(AppPage.settings),
          const SingleActivator(LogicalKeyboardKey.comma, meta: true): () =>
              _selectPage(AppPage.settings),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: c.background,
            body: FocusTraversalGroup(
              policy: OrderedTraversalPolicy(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showIntegratedTitleBar)
                    RepaintBoundary(
                      child: _TitleBar(
                        colors: c,
                        version: versionText,
                        maximized: _windowMaximized,
                        themeButton: themeButton,
                        onStartDrag: () => _windowAction('startDrag'),
                        onMinimize: () => _windowAction('minimize'),
                        onToggleMaximize: () => _windowAction('toggleMaximize'),
                        onClose: () => _windowAction('close'),
                      ),
                    ),
                  Expanded(
                    child: LayoutBuilder(builder: (context, constraints) {
                      final narrow = constraints.maxWidth < McwSize.sidebarBreakpoint;
                      final compact = narrow || _sidebarCollapsed;
                      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
                      final sidebarWidth = compact
                          ? McwSize.sidebarCompactWidth
                          : (McwSize.sidebarWidth * textScale.clamp(1.0, 1.28))
                              .clamp(
                                McwSize.sidebarWidth,
                                (constraints.maxWidth * 0.28).clamp(McwSize.sidebarWidth, 260.0),
                              );
                      final pagePadding = EdgeInsets.all(
                        narrow ? McwSpace.pagePaddingCompact : McwSpace.pagePadding,
                      );
                      final headerSection = RepaintBoundary(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _PageHeader(
                              title: titles[page]!,
                              subtitle: subtitles[page],
                              trailing: !showIntegratedTitleBar ? themeButton : null,
                              statusBadge: (session.isLive && sequence != 0)
                                  ? (advanced &&
                                          (page == AppPage.overview ||
                                              page == AppPage.diagnostics)
                                      ? McwStatusBadge(
                                          label: l[session.state.name],
                                          tone: McwStatusTone.protected,
                                          icon: Icons.circle,
                                          compact: true,
                                        )
                                      : null)
                                  : (advanced || page == AppPage.overview
                                      ? McwStatusBadge(
                                          label: l[sequence == 0
                                              ? 'connecting'
                                              : session.state.name],
                                          tone: McwStatusTone.warning,
                                          icon: Icons.warning_amber_outlined,
                                          compact: true,
                                        )
                                      : null),
                              welcomeAction: welcome && page == AppPage.overview
                                  ? OutlinedButton.icon(
                                      style: mcwSecondaryButtonStyle(context),
                                      onPressed: () => _welcome(context, l),
                                      icon: const Icon(Icons.help_outline,
                                          size: McwSize.iconMd),
                                      label: Text(l['firstRun']),
                                    )
                                  : null,
                            ),
                            if (advanced &&
                                (session.error != null ||
                                    (snapshot != null && page == AppPage.diagnostics))) ...[
                              const SizedBox(height: McwSpace.md),
                              _EngineStrip(
                                colors: c,
                                modeLabel: l[engineModeKey],
                                detail: snapshot == null
                                    ? null
                                    : '${l['reportVersion']} ${snapshot.engine['version']} · ${snapshot.engine['platform']} · ${l[snapshot.engine['state'] as String]}',
                                engineDetail: snapshot?.engine['detail'] as String?,
                                error: session.error,
                              ),
                            ],
                            if (!advanced && (!session.isLive || sequence == 0)) ...[
                              const SizedBox(height: McwSpace.md),
                              McwNoticeBanner(
                                text: l[sequence == null || sequence == 0
                                    ? 'waitingForMonitoring'
                                    : session.state.name],
                                tone: McwStatusTone.warning,
                              ),
                            ],
                            if (advanced &&
                                page == AppPage.overview &&
                                session.error == null &&
                                snapshot?.engine['detail'] is String &&
                                (snapshot!.engine['detail'] as String).isNotEmpty) ...[
                              const SizedBox(height: McwSpace.sm),
                              McwNoticeBanner(
                                text: snapshot.engine['detail'] as String,
                                tone: McwStatusTone.warning,
                              ),
                            ],
                            const SizedBox(height: McwSpace.sectionGap),
                          ],
                        ),
                      );
                      final advancedFooter = advanced
                          ? RepaintBoundary(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: McwSpace.sectionGap),
                                  Divider(color: c.borderSubtle, height: 1),
                                  const SizedBox(height: McwSpace.sm),
                                  Text(l['limits'], style: c.muted),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: McwSpace.lg,
                                    runSpacing: 4,
                                    children: [
                                      RepaintBoundary(
                                        child: _LocalClockText(
                                          label: l['clock'],
                                          style: c.numeric
                                              .copyWith(fontSize: 11.5, color: c.textMuted),
                                        ),
                                      ),
                                      RepaintBoundary(
                                        child: ListenableBuilder(
                                          listenable: session,
                                          builder: (context, _) {
                                            final live = session.snapshot;
                                            final style = c.numeric.copyWith(
                                              fontSize: 11.5,
                                              color: c.textMuted,
                                            );
                                            return Wrap(
                                              spacing: McwSpace.lg,
                                              runSpacing: 4,
                                              children: [
                                                Text(
                                                  '${l['lastUpdate']}: ${session.receivedAt == null ? '—' : _time(session.receivedAt!)}',
                                                  style: style,
                                                ),
                                                if (live != null)
                                                  Text(
                                                    '${l['observedAt']}: ${live.data['observed_at']} · #${live.sequence}',
                                                    style: style,
                                                  ),
                                              ],
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            )
                          : null;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          RepaintBoundary(
                            child: _Sidebar(
                              colors: c,
                              width: sidebarWidth,
                              compact: compact,
                              canCollapse: !narrow,
                              collapsed: _sidebarCollapsed,
                              onToggleCollapse: () =>
                                  setState(() => _sidebarCollapsed = !_sidebarCollapsed),
                              showBrand: !showIntegratedTitleBar,
                              sectionLabel: l['navSectionMain'],
                              compactScript: locale == 'ru' || locale == 'ja' || locale == 'zh',
                              collapseTooltip:
                                  l[_sidebarCollapsed ? 'sidebarExpand' : 'sidebarCollapse'],
                              pages: pages,
                              titles: titles,
                              selected: page,
                              onSelect: _selectPage,
                              footerTitle: advanced
                                  ? (snapshot != null
                                      ? ((snapshot.protection('camera')['requested'] == true &&
                                              snapshot.protection('camera')['service_active'] != true)
                                          ? l['cameraNeedsReactivation']
                                          : l[snapshot.engine['state'] as String])
                                      : null)
                                  : l['sidebarShortcutsHint'],
                              footerText: advanced && snapshot != null
                                  ? 'v${snapshot.engine['version']} · ${snapshot.engine['platform']}'
                                  : 'Alt+Home · Alt+H · Ctrl+,',
                              footerTone: advanced
                                  ? (snapshot?.engine['state'] == 'healthy' &&
                                          session.isLive &&
                                          !(snapshot?.protection('camera')['requested'] == true &&
                                              snapshot?.protection('camera')['service_active'] != true)
                                      ? McwStatusTone.protected
                                      : McwStatusTone.warning)
                                  : null,
                            ),
                          ),
                          Expanded(
                            child: RepaintBoundary(
                              child: NotificationListener<ScrollNotification>(
                                onNotification: _onScrollNotification,
                                child: NotificationListener<ScrollMetricsNotification>(
                                  onNotification: _onScrollMetricsNotification,
                                  child: page == AppPage.history
                                      ? HistoryPanel(
                                          key: const ValueKey(AppPage.history),
                                          client: consultation,
                                          locale: locale,
                                          advanced: advanced,
                                          useViewport: true,
                                          viewportPadding: pagePadding,
                                          maxContentWidth: McwSize.maxContentWidth,
                                          viewportHeader: headerSection,
                                          viewportFooter: advancedFooter,
                                        )
                                      : SingleChildScrollView(
                                          key: ValueKey(page),
                                          padding: pagePadding,
                                          child: Center(
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                  maxWidth: McwSize.maxContentWidth),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  headerSection,
                                                  if (page == AppPage.overview)
                                                    ..._overview(c, l, snapshot),
                                                  if (page == AppPage.controls) ...[
                                                    ManualPrivacyLockPanel(
                                                      client: consultation,
                                                      locale: locale,
                                                      advanced: advanced,
                                                    ),
                                                    const SizedBox(height: McwSpace.cardGap),
                                                    FavoritesPanel(
                                                      client: consultation,
                                                      locale: locale,
                                                    ),
                                                    const SizedBox(height: McwSpace.cardGap),
                                                    if (advanced && snapshot != null) ...[
                                                      ObservationSessionPanel(
                                                        client: consultation,
                                                        locale: locale,
                                                        status: snapshot.observationSession,
                                                      ),
                                                      const SizedBox(height: McwSpace.cardGap),
                                                    ],
                                                    if (advanced) ...[
                                                      PerAppRulesPanel(
                                                        client: consultation,
                                                        locale: locale,
                                                        advanced: true,
                                                      ),
                                                      const SizedBox(height: McwSpace.cardGap),
                                                    ],
                                                    NativeToolsPanel(
                                                      client: consultation,
                                                      locale: locale,
                                                      accesses: advanced
                                                          ? snapshot?.accesses ?? const []
                                                          : const [],
                                                    ),
                                                  ],
                                                  if (page == AppPage.settings)
                                                    ..._settings(context, c, l, locale, snapshot,
                                                        canChangeAppearance),
                                                  if (page == AppPage.diagnostics) ...[
                                                    DetailedDiagnosticsPanel(
                                                        client: consultation, locale: locale),
                                                    const SizedBox(height: McwSpace.cardGap),
                                                    NetworkCorrelationPanel(
                                                        client: consultation, locale: locale),
                                                    const SizedBox(height: McwSpace.cardGap),
                                                    PerformanceDiagnosticsPanel(locale: locale),
                                                    const SizedBox(height: McwSpace.sectionGap),
                                                    McwSectionHeader(title: l['reportLive']),
                                                    ..._diagnostics(c, l, snapshot),
                                                  ],
                                                  if (page == AppPage.about)
                                                    ..._about(context, c, l, snapshot),
                                                  if (advancedFooter != null) advancedFooter,
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _themeLabel(String value) => value == 'system' ? 'systemTheme' : value;

  List<Widget> _settings(
    BuildContext context,
    McwColors c,
    Labels l,
    String locale,
    wire.Snapshot? snapshot,
    bool editable,
  ) {
    final search = settingsSearch.trim().toLowerCase();
    final searching = search.isNotEmpty;
    bool matches(List<String> keys) =>
        !searching || keys.any((key) => l[key].toLowerCase().contains(search));
    bool tabVisible(_SettingsTab tab) =>
        searching || _settingsTab == _SettingsTab.all || _settingsTab == tab;
    final monochrome = preferenceCommands.view?.values?.monochromeIcons;

    final tabs = <({ _SettingsTab value, String label, String? id })>[
      (value: _SettingsTab.all, label: l['settingsTabAll'], id: 'settings.tab.all'),
      (
        value: _SettingsTab.appearance,
        label: l['settingsTabAppearance'],
        id: 'settings.tab.appearance',
      ),
      (value: _SettingsTab.alerts, label: l['settingsTabAlerts'], id: 'settings.tab.alerts'),
      (value: _SettingsTab.startup, label: l['settingsTabStartup'], id: 'settings.tab.startup'),
      (value: _SettingsTab.updates, label: l['settingsTabUpdates'], id: 'settings.tab.updates'),
      if (advanced)
        (
          value: _SettingsTab.advanced,
          label: l['settingsTabAdvanced'],
          id: 'settings.tab.advanced',
        ),
    ];

    final showAppearance = tabVisible(_SettingsTab.appearance) &&
        matches([
          'appearanceTheme',
          'interfaceLanguage',
          'interfaceMode',
          'simpleMode',
          'advancedMode',
          'firstRun',
          'resetAppearance',
          'monochromeIcons',
        ]);
    final showStartup = tabVisible(_SettingsTab.startup) && matches(['autostartTitle']);
    final showUpdates = tabVisible(_SettingsTab.updates) &&
        matches(['checkUpdates', 'automaticUpdates', 'latestCompatible']);
    final showAlerts =
        tabVisible(_SettingsTab.alerts) && matches(['notifications', 'history', 'sound']);
    final showAssessment =
        advanced && tabVisible(_SettingsTab.advanced) && matches(['profile', 'protection']);

    final nothingMatched = searching &&
        !showAppearance &&
        !showStartup &&
        !showUpdates &&
        !showAlerts &&
        !showAssessment;

    return [
      McwCategoryTabs<_SettingsTab>(
        items: tabs,
        selected: _settingsTab,
        onSelected: (tab) => setState(() => _settingsTab = tab),
      ),
      const SizedBox(height: McwSpace.cardGap),
      TextFormField(
        key: const ValueKey('settings.search'),
        initialValue: settingsSearch,
        style: c.body,
        decoration: InputDecoration(
          hintText: l['settingsSearch'],
          prefixIcon: const Icon(Icons.search, size: McwSize.iconMd),
          prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
        onChanged: (value) => setState(() => settingsSearch = value),
      ),
      const SizedBox(height: McwSpace.cardGap),
      if (nothingMatched)
        McwSurface(
          child: McwEmptyState(
            icon: Icons.search_off_outlined,
            message: l['settingsNoMatches'],
          ),
        ),
      if (showAppearance) ...[
        McwSurface(
          padding: const EdgeInsets.symmetric(horizontal: McwSpace.cardPadding, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              McwSettingRow(
                title: l['appearanceTheme'],
                showDivider: true,
                control: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final value in desktopThemes)
                      ChoiceChip(
                        label: Text(l[_themeLabel(value)]),
                        selected: themeMode == value,
                        onSelected: editable
                            ? (selected) {
                                if (selected) _setAppearance(theme: value);
                              }
                            : null,
                      ),
                  ],
                ),
              ),
              McwSettingRow(
                title: l['interfaceMode'],
                showDivider: true,
                control: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final value in [false, true])
                      ChoiceChip(
                        key: ValueKey('settings.mode.$value'),
                        label: Text(l[value ? 'advancedMode' : 'simpleMode']),
                        selected: advanced == value,
                        onSelected: editable
                            ? (selected) {
                                if (selected) _setAppearance(showAdvanced: value);
                              }
                            : null,
                      ),
                  ],
                ),
              ),
              McwSettingRow(
                title: l['interfaceLanguage'],
                description: l['languageWindowOnly'],
                showDivider: monochrome != null,
                control: InterfaceLanguagePicker(
                  value: languageOverride,
                  nativeLocale: snapshot?.locale ?? 'en',
                  compactHeader: true,
                  onChanged: (value) => setState(() => languageOverride = value),
                ),
              ),
              if (monochrome != null)
                McwSwitchRow(
                  title: Text(
                    l['monochromeIcons'],
                    style: c.body.copyWith(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    l['monochromeIconsDesc'],
                    style: c.muted,
                  ),
                  value: monochrome,
                  onChanged: preferenceCommands.canChange(PreferenceKey.monochromeIcons)
                      ? (value) => preferenceCommands.request(PreferenceKey.monochromeIcons, value)
                      : null,
                ),
              Divider(color: c.borderSubtle, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      style: mcwSecondaryButtonStyle(context),
                      onPressed: () => _welcome(context, l),
                      icon: const Icon(Icons.help_outline, size: McwSize.iconMd),
                      label: Text(l['firstRun']),
                    ),
                    OutlinedButton.icon(
                      style: mcwSecondaryButtonStyle(context),
                      onPressed: editable
                          ? () async {
                              if (await _confirm(context, l, 'resetAppearance') && mounted) {
                                _setAppearance(
                                  theme: 'system',
                                  showAdvanced: false,
                                  lastPage: 'overview',
                                  onboardingSeen: false,
                                );
                                setState(() => languageOverride = null);
                              }
                            }
                          : null,
                      icon: const Icon(Icons.restart_alt, size: McwSize.iconMd),
                      label: Text(l['resetAppearance']),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: McwSpace.cardGap),
      ],
      if (showStartup) ...[
        AutostartPanel(client: consultation, locale: locale, advanced: advanced),
        const SizedBox(height: McwSpace.cardGap),
      ],
      if (showUpdates) ...[
        _updates(context, c, l, snapshot?.engine['version'] as String?),
        const SizedBox(height: McwSpace.cardGap),
      ],
      if (showAlerts || showAssessment) ...[
        PreferencesPanel(
          client: preferenceCommands,
          locale: locale,
          advanced: advanced,
          nativePlatform: snapshot?.engine['platform'] as String?,
          showAlerts: showAlerts,
          showHistory: showAlerts,
          showAssessment: showAssessment,
        ),
        if (showAlerts) ...[
          const SizedBox(height: McwSpace.cardGap),
          SettingsM3Panel(client: consultation, locale: locale),
          const SizedBox(height: McwSpace.cardGap),
          AppAlertsAndShortcutsPanel(client: consultation, locale: locale),
        ],
      ],
    ];
  }

  Widget _updates(BuildContext context, McwColors c, Labels l, String? version) =>
      ListenableBuilder(
        listenable: Listenable.merge([consultation, preferenceCommands]),
        builder: (context, _) {
          final result = consultation.toolsReport?.releaseCheck;
          final preferences = preferenceCommands.view?.values;
          final automatic = preferences?.automaticUpdates;
          final lastAuto = preferences?.lastAutomaticCheck;
          final lastCheck = result == null || (lastAuto?.isAfter(result.checkedAt) ?? false)
              ? lastAuto
              : result.checkedAt;
          final previous =
              result != null && (consultation.toolsStatus.busy || consultation.toolsStale);
          return McwSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(l['reportVersion'], style: c.cardTitle),
                          McwStatusBadge(
                            label: version ?? '—',
                            tone: McwStatusTone.unknown,
                            compact: true,
                          ),
                        ],
                      ),
                      OutlinedButton.icon(
                        style: mcwSecondaryButtonStyle(context),
                        icon: const Icon(Icons.sync, size: McwSize.iconMd),
                        label: Text(l['checkUpdates']),
                        onPressed: consultation.canRequest ? _checkUpdates : null,
                      ),
                    ],
                  ),
                ),
                if (automatic != null) ...[
                  const SizedBox(height: 8),
                  McwSwitchRow(
                    title: Text(l['automaticUpdates'], style: c.body),
                    value: automatic,
                    onChanged: preferenceCommands.canChange(PreferenceKey.automaticUpdates)
                        ? (value) =>
                            preferenceCommands.request(PreferenceKey.automaticUpdates, value)
                        : null,
                  ),
                ],
                if (consultation.toolsStatus.busy) ...[
                  const SizedBox(height: 6),
                  const LinearProgressIndicator(),
                ],
                if (updateCheckFailed) ...[
                  const SizedBox(height: 8),
                  McwNoticeBanner(text: l['updateCheckFailed'], tone: McwStatusTone.active),
                ],
                if (previous) ...[
                  const SizedBox(height: 8),
                  McwNoticeBanner(text: l['reportPrevious'], tone: McwStatusTone.warning),
                ],
                if (lastCheck != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${l['releaseCheckedAt']}: ${formatLocalDateTime(context, lastCheck)}',
                    style: c.numeric.copyWith(fontSize: 11.5, color: c.textMuted),
                  ),
                ],
                if (result != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${l['latestCompatible']}: ${result.tag ?? l['noCompatibleRelease']}',
                    style: c.body,
                  ),
                  if (result.notes.isNotEmpty)
                    ExpansionTile(
                      title: Text(l['whatsNew'], style: c.bodyStrong),
                      children: [SelectableText(result.notes, style: c.secondary)],
                    ),
                  if (result.available && !previous && result.url != null) ...[
                    const SizedBox(height: 10),
                    FilledButton(
                      style: mcwPrimaryButtonStyle(context),
                      onPressed: () => _openRelease(context, l, result.url!),
                      child: Text(l['openOfficialRelease']),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      );

  Future<void> _checkUpdates() async {
    setState(() => updateCheckFailed = false);
    try {
      await consultation.requestTools(const ToolsRequest.checkUpdates());
    } catch (_) {
      if (mounted) setState(() => updateCheckFailed = true);
    }
  }

  Future<void> _openRelease(BuildContext context, Labels l, String url) async {
    if (!await _confirm(context, l, 'openOfficialRelease') || !context.mounted) return;
    try {
      final windows = Platform.environment['SystemRoot'];
      final program = Platform.isWindows && windows != null
          ? '$windows\\explorer.exe'
          : Platform.isMacOS
              ? '/usr/bin/open'
              : '/usr/bin/xdg-open';
      await Process.start(program, [url], mode: ProcessStartMode.detached);
    } on ProcessException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: SelectableText(url)));
      }
    }
  }

  Future<bool> _confirm(BuildContext context, Labels l, String prompt) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l[prompt]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l['no'])),
            FilledButton(
              style: mcwPrimaryButtonStyle(context),
              onPressed: () => Navigator.pop(context, true),
              child: Text(l['yes']),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _welcome(BuildContext context, Labels l) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l['firstRun']),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final key in [
                  'welcomeObservation',
                  'welcomeProtection',
                  'welcomeBackground',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(l[key]),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            style: mcwPrimaryButtonStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l['done']),
          ),
        ],
      ),
    );
    if (done == true && mounted) _setAppearance(onboardingSeen: true);
  }

  List<Widget> _overview(McwColors c, Labels l, wire.Snapshot? snapshot) => [
    if (!session.isLive && snapshot != null) ...[
      McwNoticeBanner(text: l['historical'], tone: McwStatusTone.warning),
      const SizedBox(height: McwSpace.cardGap),
    ],
    LayoutBuilder(builder: (context, constraints) {
      final twoColumn = constraints.maxWidth >= McwSize.twoColumnBreakpoint;
      final cards = <Widget>[
        for (var i = 0; i < 2; i++)
          _resource(c, l, wire.resourceNames[i], snapshot, i, equalizeHeight: twoColumn),
      ];
      if (!twoColumn) {
        return Column(children: [cards[0], const SizedBox(height: McwSpace.cardGap), cards[1]]);
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: McwSpace.cardGap),
            Expanded(child: cards[1]),
          ],
        ),
      );
    }),
    if (advanced && snapshot?.engine['platform'] == 'windows') ...[
      const SizedBox(height: McwSpace.cardGap),
      MicrophoneCommandPanel(
        client: microphoneCommands,
        locale: languageOverride ?? snapshot?.locale ?? 'en',
        snapshot: snapshot,
      ),
    ],
    const SizedBox(height: McwSpace.sectionGap + 2),
    McwSectionHeader(title: l['applications']),
    McwSurface(
      padding: const EdgeInsets.symmetric(horizontal: McwSpace.cardPadding, vertical: 10),
      child: ObservationView(
        accesses: session.isLive || advanced ? snapshot?.accesses ?? const [] : const [],
        advanced: advanced,
        locale: languageOverride ?? snapshot?.locale ?? 'en',
        resource: viewResource,
        minimumRisk: viewMinimumRisk,
        includeReady: viewIncludeReady,
        onResource: (value) => setState(() => viewResource = value),
        onMinimumRisk: (value) => setState(() => viewMinimumRisk = value),
        onIncludeReady: (value) => setState(() => viewIncludeReady = value),
      ),
    ),
    if (snapshot?.truncated ?? false) ...[
      const SizedBox(height: McwSpace.sm),
      McwNoticeBanner(text: l['truncated'], tone: McwStatusTone.warning),
    ],
    if (consultation.operational) ...[
      const SizedBox(height: McwSpace.cardGap),
      ManualPrivacyLockPanel(
        client: consultation,
        locale: languageOverride ?? snapshot?.locale ?? 'en',
        advanced: advanced,
        compact: true,
      ),
      const SizedBox(height: McwSpace.cardGap),
      FavoritesPanel(
        client: consultation,
        locale: languageOverride ?? snapshot?.locale ?? 'en',
        hideWhenEmpty: true,
      ),
    ],
    if (!advanced && consultation.operational) ...[
      const SizedBox(height: McwSpace.sectionGap),
      PerAppRulesPanel(
        client: consultation,
        locale: languageOverride ?? snapshot?.locale ?? 'en',
        advanced: false,
      ),
    ],
  ];

  Widget _resource(
    McwColors c,
    Labels l,
    String name,
    wire.Snapshot? snapshot,
    int index, {
    required bool equalizeHeight,
  }) {
    final resource = snapshot?.resources[index];
    final activity = session.isLive && session.sequence != 0 && resource != null
        ? snapshot!.activity(resource)
        : 'unknown';
    final protection = session.isLive ? snapshot?.protection(name) : null;
    final protectionState = protection?['state'] as String? ?? 'unknown';
    final protectionLabel = advanced
        ? protectionState
        : switch (protectionState) {
            'muted' => 'microphoneIsMuted',
            'unmuted' => 'microphoneNotMuted',
            'mixed' => 'microphonePartlyMuted',
            _ => protectionState,
          };
    final isMic = name == 'microphone';
    final isProtected = protectionState == 'muted' || protectionState == 'blocked';
    final isPartial = protectionState == 'mixed';
    final needsAttention =
        protection?['requested'] == true && protection?['service_active'] != true;
    final isActive = activity == 'active';
    final isReady = activity == 'ready';
    final isUnknown = activity == 'unknown';

    final statusTone = isActive
        ? McwStatusTone.active
        : isReady || isUnknown || needsAttention
            ? McwStatusTone.warning
            : isProtected
                ? McwStatusTone.protected
                : McwStatusTone.unknown;

    final (statusFg, statusIconColor, _, _) = c.toneColors(statusTone);

    final badgeIcon = isMic
        ? (isActive
            ? Icons.mic
            : isProtected
                ? Icons.mic_off
                : Icons.mic_none)
        : (isActive
            ? Icons.videocam
            : isProtected
                ? Icons.videocam_off
                : Icons.videocam_outlined);

    final activityIcon = isActive
        ? Icons.fiber_manual_record
        : isReady
            ? Icons.sensors_outlined
            : isUnknown
                ? Icons.help_outline
                : Icons.check_circle_outline;

    final headlineText = advanced
        ? l[activity == 'ready' ? 'readyUnconfirmed' : activity]
        : l[switch (activity) {
            'active' => 'statusActiveHeadline',
            'ready' => 'statusReadyHeadline',
            'unknown' => 'statusUnknownHeadline',
            _ => 'statusIdleHeadline',
          }];

    final activeAccesses = session.isLive && snapshot != null
        ? snapshot.accesses
            .where((a) => a['resource'] == name && a['activity'] == 'active')
            .toList(growable: false)
        : const <Map<String, dynamic>>[];
    if (_hasMissingAppIcons(activeAccesses)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureAppIcons(activeAccesses);
      });
    }

    final protectionTone = isProtected
        ? McwStatusTone.protected
        : isPartial || needsAttention
            ? McwStatusTone.warning
            : McwStatusTone.unknown;
    final protectionIcon = isProtected
        ? Icons.verified_user_outlined
        : isPartial || needsAttention
            ? Icons.warning_amber_outlined
            : Icons.shield_outlined;

    final coverageText = advanced
        ? '${l['coverage']}: ${l[resource?['coverage'] as String? ?? 'unavailable']}'
        : l[session.isLive && session.sequence != 0
            ? switch (resource?['coverage']) {
                'complete' => 'monitoringActive',
                'incomplete' => 'monitoringPartial',
                _ => 'monitoringUnavailable',
              }
            : 'monitoringUnavailable'];

    final monitoringHealthy =
        session.isLive && session.sequence != 0 && resource?['coverage'] == 'complete';

    return McwSurface(
      borderColor: isActive ? c.activeBorder : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              McwResourceIcon(icon: badgeIcon, tone: statusTone),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l[name], style: c.sectionTitle),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: monitoringHealthy ? c.protectedIcon : c.warningIcon,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            coverageText,
                            style: c.muted,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: McwSpace.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                activityIcon,
                size: isActive ? 13 : 18,
                color: isActive ? statusIconColor : (isUnknown || isReady ? statusIconColor : c.textMuted),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  headlineText,
                  style: c.heroValue.copyWith(
                    color: isActive
                        ? statusFg
                        : isReady || isUnknown
                            ? statusFg
                            : c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (activeAccesses.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (var ai = 0; ai < activeAccesses.length; ai++) ...[
              if (ai > 0) const SizedBox(height: 6),
              Builder(builder: (context) {
                final item = activeAccesses[ai];
                final rawApp = item['application'] as String?;
                final label = friendlyAppName(rawApp, unattributedFallback: l['unidentifiedApp']);
                final exe = item['executable'] as String?;
                final iconBytes = exe == null ? null : _appIcons[exe];
                final startedRaw = item['started_at'] as String?;
                final startedAt = startedRaw == null ? null : DateTime.tryParse(startedRaw);
                final elapsedText =
                    startedAt == null ? null : formatElapsedDuration(startedAt, DateTime.now().toUtc());
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: c.activeTint,
                    borderRadius: McwRadius.controlBorder,
                    border: Border.all(color: c.activeBorder.withValues(alpha: 0.65)),
                  ),
                  child: Row(
                    children: [
                      if (iconBytes != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.memory(
                            iconBytes,
                            width: 18,
                            height: 18,
                            cacheWidth: 36,
                            cacheHeight: 36,
                            gaplessPlayback: true,
                            fit: BoxFit.contain,
                            excludeFromSemantics: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ] else ...[
                        Icon(
                          isUnattributedApp(rawApp)
                              ? Icons.help_outline
                              : (isMic ? Icons.mic : Icons.videocam),
                          size: 15,
                          color: c.activeIcon,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          advanced ? '${l['activeUsageLabel']} · $label' : label,
                          style: c.bodyStrong.copyWith(color: c.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (elapsedText != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          elapsedText,
                          style: c.numeric.copyWith(color: c.active, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                );
              }),
            ],
          ],
          if (advanced && resource != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: McwSpace.md,
              runSpacing: 2,
              children: [
                Text(
                  '${l['confidence']}: ${l[resource['confidence'] as String? ?? 'unknown']}',
                  style: c.muted,
                ),
                Text(
                  '${l['active']}: ${resource['active_count']} · ${l['ready']}: ${resource['ready_count']}',
                  style: c.numeric.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ],
          const SizedBox(height: McwSpace.md + 2),
          Divider(color: c.borderSubtle, height: 1),
          const SizedBox(height: 12),
          McwStatusBadge(
            label: l[protectionLabel],
            tone: protectionTone,
            icon: protectionIcon,
          ),
          if (advanced) ...[
            const SizedBox(height: McwSpace.sm),
            McwKeyValueRow(
              label: l['requested'],
              value: _truth(l, protection?['requested']),
            ),
            const SizedBox(height: 3),
            McwKeyValueRow(
              label: l['guard'],
              value: _truth(l, protection?['service_active']),
            ),
          ],
          if (needsAttention) ...[
            const SizedBox(height: 8),
            if (!isMic && snapshot?.engine['platform'] == 'windows')
              CameraReactivationAction(
                client: consultation,
                locale: languageOverride ?? snapshot?.locale ?? 'en',
                advanced: advanced,
                detail: protection?['detail'] as String?,
              )
            else
              Text(
                l[advanced ? 'guardMissing' : 'protectionNeedsAttention'],
                style: c.secondary.copyWith(color: c.warning),
              ),
          ],
          if (!advanced && snapshot != null) ...[
            if (equalizeHeight) const Spacer(),
            const SizedBox(height: McwSpace.md + 2),
            if (name == 'microphone' && snapshot.engine['platform'] == 'windows')
              MicrophoneCommandPanel(
                client: microphoneCommands,
                locale: languageOverride ?? snapshot.locale,
                snapshot: snapshot,
                compact: true,
              )
            else
              NativeToolsPanel(
                key: ValueKey('overview.controls.$name'),
                client: consultation,
                locale: languageOverride ?? snapshot.locale,
                accesses: const [],
                resource: name,
              ),
          ],
        ],
      ),
    );
  }

  static const _windowsSensorDetail =
      'Windows sensor streaming reports; cameras or capture paths not exposed by this API still rely on privacy intervals. No camera media is opened.';

  List<Widget> _diagnostics(McwColors c, Labels l, wire.Snapshot? snapshot) => [
    Text(l['collectors'], style: c.cardTitle),
    const SizedBox(height: McwSpace.sm),
    McwSurface(
      padding: const EdgeInsets.symmetric(horizontal: McwSpace.cardPadding, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (snapshot == null || snapshot.collectors.isEmpty)
            McwEmptyState(icon: Icons.sensors_off_outlined, message: l['noEvidence']),
          if (snapshot != null)
            for (var i = 0; i < snapshot.collectors.length; i++) ...[
              if (i > 0) Divider(color: c.borderSubtle, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            snapshot.collectors[i]['collector'] as String,
                            style: c.bodyStrong,
                          ),
                        ),
                        const SizedBox(width: McwSpace.sm),
                        McwStatusBadge(
                          label: l[snapshot.collectors[i]['state'] as String],
                          compact: true,
                          tone: switch (snapshot.collectors[i]['state']) {
                            'healthy' => McwStatusTone.protected,
                            'degraded' => McwStatusTone.warning,
                            _ => McwStatusTone.active,
                          },
                          icon: switch (snapshot.collectors[i]['state']) {
                            'healthy' => Icons.check_circle_outline,
                            'degraded' => Icons.warning_amber_outlined,
                            _ => Icons.error_outline,
                          },
                        ),
                      ],
                    ),
                    if (snapshot.collectors[i]['detail'] case final String detail) ...[
                      const SizedBox(height: 3),
                      Text(
                        detail == _windowsSensorDetail ? l['sensorActivityDetail'] : detail,
                        style: c.secondary,
                      ),
                    ],
                  ],
                ),
              ),
            ],
        ],
      ),
    ),
    if (snapshot != null) ...[
      const SizedBox(height: McwSpace.sm),
      for (final resource in snapshot.resources)
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
            '${l[resource['resource'] as String]} · ${l['coverage']}: ${l[resource['coverage'] as String]} · ${l['confidence']}: ${l[resource['confidence'] as String? ?? 'unknown']}',
            style: c.secondary,
          ),
        ),
      const SizedBox(height: 4),
      Text(
        '${l['gaps']}: ${snapshot.gaps.isEmpty ? '—' : snapshot.gaps.map((name) => l[name]).join(', ')}',
        style: c.secondary,
      ),
    ],
    const SizedBox(height: McwSpace.sectionGap),
    Text(l['protection'], style: c.cardTitle),
    const SizedBox(height: McwSpace.sm),
    McwSurface(
      padding: const EdgeInsets.symmetric(horizontal: McwSpace.cardPadding, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < wire.resourceNames.length; i++) ...[
            if (i > 0) Divider(color: c.borderSubtle, height: 1),
            Builder(builder: (_) {
              final name = wire.resourceNames[i];
              final status = snapshot?.protection(name);
              final pState = status?['state'] as String? ?? 'unknown';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(l[name], style: c.bodyStrong)),
                        McwStatusBadge(
                          label: l[pState],
                          compact: true,
                          tone: (pState == 'muted' || pState == 'blocked')
                              ? McwStatusTone.protected
                              : pState == 'mixed'
                                  ? McwStatusTone.warning
                                  : McwStatusTone.unknown,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${l['requested']}: ${_truth(l, status?['requested'])} · ${l['guard']}: ${_truth(l, status?['service_active'])}',
                      style: c.secondary,
                    ),
                    if (status?['detail'] != null)
                      Text(status!['detail'] as String, style: c.secondary),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    ),
    if (snapshot != null)
      for (final detail in snapshot.diagnostics)
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(detail, style: c.secondary)),
    if (snapshot?.truncated ?? false) ...[
      const SizedBox(height: McwSpace.sm),
      McwNoticeBanner(text: l['truncated'], tone: McwStatusTone.warning),
    ],
  ];

  List<Widget> _about(BuildContext context, McwColors c, Labels l, wire.Snapshot? snapshot) => [
    McwSurface(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.accentTint,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.accent.withValues(alpha: 0.35)),
                ),
                child: Image.asset(
                  'assets/miccamwatch.png',
                  width: 34,
                  height: 34,
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          snapshot?.engine['mode'] == 'operational'
                              ? 'MicCamWatch · ${snapshot?.engine['version'] ?? '—'}'
                              : 'MicCamWatch · ${snapshot?.engine['version'] ?? '—'} · ${l['development']}',
                          style: c.heroValue,
                        ),
                        if (kBuildLabel.isNotEmpty)
                          McwStatusBadge(
                            label: '${l['aboutDevBuild']} · $kBuildLabel',
                            tone: McwStatusTone.info,
                            compact: true,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(l['aboutTagline'], style: c.secondary),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Divider(color: c.borderSubtle, height: 1),
          const SizedBox(height: 14),
          McwKeyValueRow(label: l['aboutPrivacy'], value: l['aboutPrivacyValue'], valueColor: c.protected),
          const SizedBox(height: 8),
          McwKeyValueRow(label: l['aboutBackground'], value: l['aboutBackgroundValue']),
          const SizedBox(height: 8),
          McwKeyValueRow(label: l['aboutLicense'], value: 'MIT'),
          const SizedBox(height: 8),
          McwKeyValueRow(label: l['aboutProtocol'], value: 'IPC v${wire.protocolVersion}', tabular: true),
          if (kBuildCommit.isNotEmpty) ...[
            const SizedBox(height: 8),
            McwKeyValueRow(label: l['aboutBuildCommit'], value: kBuildCommit, tabular: true),
          ],
          if (snapshot?.engine['platform'] case final String platform) ...[
            const SizedBox(height: 8),
            McwKeyValueRow(label: l['reportPlatform'], value: platform),
          ],
          const SizedBox(height: 16),
          Divider(color: c.borderSubtle, height: 1),
          const SizedBox(height: 14),
          Text(
            advanced ? l['aboutArchitecture'] : l['welcomeBackground'],
            style: c.secondary,
          ),
          if (snapshot?.engine['version'] == '0.23.0') ...[
            const SizedBox(height: McwSpace.xs),
            ExpansionTile(
              title: Text(l['whatsNew'], style: c.bodyStrong),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(l['whatsNew0230'], style: c.secondary),
                ),
              ],
            ),
          ],
          if (advanced) ...[
            const SizedBox(height: McwSpace.xs),
            Text(
              l['aboutBoundary'],
              style: c.muted,
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                style: mcwSecondaryButtonStyle(context),
                onPressed: () => _openRelease(context, l, _repoUrl),
                icon: const Icon(Icons.open_in_new, size: McwSize.iconMd),
                label: Text(l['aboutOpenRepo']),
              ),
              Text(_repoUrl, style: c.muted),
            ],
          ),
        ],
      ),
    ),
  ];
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({
    required this.colors,
    this.version,
    required this.maximized,
    required this.themeButton,
    required this.onStartDrag,
    required this.onMinimize,
    required this.onToggleMaximize,
    required this.onClose,
  });

  final McwColors colors;
  final String? version;
  final bool maximized;
  final Widget themeButton;
  final VoidCallback onStartDrag;
  final VoidCallback onMinimize;
  final VoidCallback onToggleMaximize;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final badge = [
      if (version != null) 'v$version',
      if (kBuildLabel.isNotEmpty) kBuildLabel,
    ].join(' · ');
    return Container(
      height: McwSize.titleBarHeight,
      decoration: BoxDecoration(
        color: c.titleBar,
        border: Border(bottom: BorderSide(color: c.borderSubtle)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onDoubleTap: onToggleMaximize,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (event) {
                  if (event.buttons == 1) onStartDrag();
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 14, right: 8),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/miccamwatch.png',
                        width: 18,
                        height: 18,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          'MicCamWatch',
                          style: TextStyle(
                            fontFamily: McwColors.fontFamily,
                            fontFamilyFallback: McwColors.fontFallbacks,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                            color: c.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (badge.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: c.surfaceElevated,
                            borderRadius: McwRadius.pillBorder,
                            border: Border.all(color: c.border),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontFamily: McwColors.fontFamily,
                              fontFamilyFallback: McwColors.fontFallbacks,
                              fontSize: 10.5,
                              height: 1.2,
                              letterSpacing: 0,
                              fontWeight: FontWeight.w500,
                              color: c.textSecondary,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          FocusTraversalOrder(
            order: const NumericFocusOrder(90),
            child: Center(child: themeButton),
          ),
          const SizedBox(width: 4),
          FocusTraversalOrder(
            order: const NumericFocusOrder(91),
            child: _CaptionButton(
              icon: Icons.remove,
              tooltip: 'Minimize',
              colors: c,
              onPressed: onMinimize,
            ),
          ),
          FocusTraversalOrder(
            order: const NumericFocusOrder(92),
            child: _CaptionButton(
              icon: maximized ? Icons.filter_none : Icons.crop_square,
              iconSize: maximized ? 12.5 : 13.5,
              tooltip: maximized ? 'Restore' : 'Maximize',
              colors: c,
              onPressed: onToggleMaximize,
            ),
          ),
          FocusTraversalOrder(
            order: const NumericFocusOrder(93),
            child: _CaptionButton(
              icon: Icons.close,
              tooltip: 'Close',
              colors: c,
              isClose: true,
              onPressed: onClose,
            ),
          ),
        ],
      ),
    );
  }
}

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    required this.icon,
    this.iconSize = 15,
    required this.tooltip,
    required this.colors,
    required this.onPressed,
    this.isClose = false,
  });

  final IconData icon;
  final double iconSize;
  final String tooltip;
  final McwColors colors;
  final VoidCallback onPressed;
  final bool isClose;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final bg = _hovered
        ? (widget.isClose ? c.closeHover : c.navHover)
        : Colors.transparent;
    final fg = _hovered && widget.isClose
        ? Colors.white
        : (_hovered ? c.textPrimary : c.textSecondary);
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onPressed,
          child: Container(
            width: McwSize.winControlWidth,
            height: McwSize.titleBarHeight,
            alignment: Alignment.center,
            color: bg,
            child: Icon(widget.icon, size: widget.iconSize, color: fg),
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.colors,
    required this.width,
    required this.compact,
    required this.canCollapse,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.showBrand,
    required this.sectionLabel,
    this.compactScript = false,
    required this.collapseTooltip,
    required this.pages,
    required this.titles,
    required this.selected,
    required this.onSelect,
    this.footerTitle,
    this.footerText,
    required this.footerTone,
  });

  final McwColors colors;
  final double width;
  final bool compact;
  final bool canCollapse;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final bool showBrand;
  final String sectionLabel;
  final bool compactScript;
  final String collapseTooltip;
  final Iterable<AppPage> pages;
  final Map<AppPage, String> titles;
  final AppPage selected;
  final ValueChanged<AppPage> onSelect;
  final String? footerTitle;
  final String? footerText;
  final McwStatusTone? footerTone;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    var order = 1.0;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: c.sidebar,
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(compact ? 10 : 12, 12, compact ? 10 : 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showBrand) ...[
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 8),
                      child: Row(
                        mainAxisAlignment:
                            compact ? MainAxisAlignment.center : MainAxisAlignment.start,
                        children: [
                          Image.asset(
                            'assets/miccamwatch.png',
                            width: McwSize.brandIcon,
                            height: McwSize.brandIcon,
                            excludeFromSemantics: true,
                          ),
                          if (!compact) ...[
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'MicCamWatch',
                                style: c.cardTitle.copyWith(fontSize: 13.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (!compact)
                    Padding(
                      padding: const EdgeInsets.only(left: 10, right: 2, bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              sectionLabel.toUpperCase(),
                              style: c.caption.copyWith(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: compactScript ? 0 : 0.3,
                                color: c.textMuted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (canCollapse)
                            FocusTraversalOrder(
                              order: const NumericFocusOrder(80),
                              child: SizedBox(
                                width: 26,
                                height: 26,
                                child: IconButton(
                                  tooltip: collapseTooltip,
                                  padding: EdgeInsets.zero,
                                  iconSize: 15,
                                  icon: const Icon(Icons.chevron_left),
                                  onPressed: onToggleCollapse,
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  else if (canCollapse) ...[
                    FocusTraversalOrder(
                      order: const NumericFocusOrder(80),
                      child: Center(
                        child: IconButton(
                          tooltip: collapseTooltip,
                          iconSize: 17,
                          icon: const Icon(Icons.chevron_right),
                          onPressed: onToggleCollapse,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  for (final destination in pages)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: FocusTraversalOrder(
                        order: NumericFocusOrder(order++),
                        child: Tooltip(
                          message: titles[destination]!,
                          excludeFromSemantics: true,
                          child: Semantics(
                            identifier: 'navigation.${destination.name}',
                            selected: selected == destination,
                            child: _NavButton(
                              key: ValueKey('navigation.${destination.name}'),
                              colors: c,
                              icon: destination.icon,
                              label: titles[destination]!,
                              selected: selected == destination,
                              compact: compact,
                              onPressed: () => onSelect(destination),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!compact && footerText != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                decoration: BoxDecoration(
                  color: c.surfaceSubtle,
                  borderRadius: McwRadius.cardCompactBorder,
                  border: Border.all(color: c.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (footerTitle != null) ...[
                      Row(
                        children: [
                          if (footerTone != null) ...[
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: c.toneColors(footerTone!).$2,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              footerTitle!,
                              style: c.caption.copyWith(
                                color: c.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                    ],
                    Text(
                      footerText!,
                      style: c.numeric.copyWith(fontSize: 10.5, color: c.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    super.key,
    required this.colors,
    required this.icon,
    required this.label,
    required this.selected,
    required this.compact,
    required this.onPressed,
  });

  final McwColors colors;
  final IconData icon;
  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Stack(
      alignment: Alignment.centerLeft,
      children: [
        SizedBox(
          width: double.infinity,
          child: TextButton(
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(Size(0, McwSize.navItemHeight)),
              alignment: compact ? Alignment.center : Alignment.centerLeft,
              padding: WidgetStatePropertyAll(
                compact
                    ? const EdgeInsets.symmetric(horizontal: 4, vertical: 8)
                    : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: McwRadius.controlBorder),
              ),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (selected) return c.accentTint;
                if (states.contains(WidgetState.hovered)) return c.navHover;
                return Colors.transparent;
              }),
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (selected) return c.accentText;
                if (states.contains(WidgetState.hovered)) return c.textPrimary;
                return c.textSecondary;
              }),
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(color: c.accent, width: 1.5);
                }
                return BorderSide.none;
              }),
            ),
            onPressed: onPressed,
            child: compact
                ? Icon(icon, semanticLabel: label, size: McwSize.iconLg)
                : Row(
                    children: [
                      Icon(icon, size: McwSize.iconMd + 1),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontFamily: McwColors.fontFamily,
                            fontFamilyFallback: McwColors.fontFallbacks,
                            fontSize: 13.5,
                            height: 1.2,
                            letterSpacing: 0,
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        if (selected && !compact)
          Positioned(
            left: 0,
            top: 9,
            bottom: 9,
            child: IgnorePointer(
              child: Container(
                width: 3,
                decoration: BoxDecoration(
                  color: c.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    this.subtitle,
    this.trailing,
    this.statusBadge,
    this.welcomeAction,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? statusBadge;
  final Widget? welcomeAction;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(title, style: c.pageTitle),
                  ?statusBadge,
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: c.pageSubtitle),
              ],
            ],
          ),
        ),
        if (welcomeAction != null || trailing != null) ...[
          const SizedBox(width: McwSpace.sm),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ?welcomeAction,
              if (welcomeAction != null && trailing != null) const SizedBox(width: 6),
              ?trailing,
            ],
          ),
        ],
      ],
    );
  }
}

class _EngineStrip extends StatelessWidget {
  const _EngineStrip({
    required this.colors,
    required this.modeLabel,
    this.detail,
    this.engineDetail,
    this.error,
  });

  final McwColors colors;
  final String modeLabel;
  final String? detail;
  final String? engineDetail;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: McwRadius.controlBorder,
        border: Border.all(color: c.borderSubtle),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 3,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            modeLabel,
            style: c.secondary.copyWith(color: c.textPrimary, fontWeight: FontWeight.w600),
          ),
          if (detail != null) Text(detail!, style: c.secondary),
          if (engineDetail != null) Text(engineDetail!, style: c.secondary.copyWith(color: c.warning)),
          if (error != null) Text(error!, style: c.secondary.copyWith(color: c.active)),
        ],
      ),
    );
  }
}

String _time(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}:${date.second.toString().padLeft(2, '0')}';

String _truth(Labels l, Object? value) => l[value == true ? 'yes' : value == false ? 'no' : 'unknown'];

class _LocalClockText extends StatefulWidget {
  const _LocalClockText({required this.label, required this.style});
  final String label;
  final TextStyle style;
  @override
  State<_LocalClockText> createState() => _LocalClockTextState();
}

class _LocalClockTextState extends State<_LocalClockText> {
  late final Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text('${widget.label}: ${_time(_now)}', style: widget.style);
}

/// Presentation only: native CLI/policy language and preferences are never changed.
class InterfaceLanguagePicker extends StatelessWidget {
  const InterfaceLanguagePicker({
    super.key,
    required this.value,
    required this.nativeLocale,
    required this.onChanged,
    this.compactHeader = false,
  });
  final String? value;
  final String nativeLocale;
  final ValueChanged<String?> onChanged;
  final bool compactHeader;

  static const languages = <String, String>{
    'en': 'English',
    'fr': 'Français',
    'de': 'Deutsch',
    'es': 'Español',
    'ja': '日本語',
    'zh': '中文',
    'ru': 'Русский',
  };

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final l = Labels(value ?? nativeLocale);
    final labelText = value == null
        ? '${l['languageFromEngine']} (${languages[nativeLocale] ?? nativeLocale})'
        : languages[value]!;
    final optionStyle = c.body.copyWith(letterSpacing: 0);
    final picker = MenuAnchor(
      menuChildren: [
        for (final choice in <String?>[null, ...languages.keys])
          Semantics(
            identifier: 'language.${choice ?? 'engine'}',
            child: MenuItemButton(
              onPressed: () => onChanged(choice),
              leadingIcon: value == choice
                  ? const Icon(Icons.check, size: McwSize.iconSm)
                  : const SizedBox(width: McwSize.iconSm),
              child: Text(
                choice == null
                    ? '${l['languageFromEngine']} (${languages[nativeLocale] ?? nativeLocale})'
                    : languages[choice]!,
                style: optionStyle,
              ),
            ),
          ),
      ],
      builder: (context, controller, child) => Semantics(
        identifier: 'preferences.language',
        child: OutlinedButton.icon(
          style: mcwSecondaryButtonStyle(context),
          onPressed: () => controller.isOpen ? controller.close() : controller.open(),
          icon: const Icon(Icons.language, size: McwSize.iconMd),
          label: Text(labelText, style: optionStyle.copyWith(fontWeight: FontWeight.w500)),
        ),
      ),
    );
    if (compactHeader) return picker;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l['interfaceLanguage'], style: McwColors.of(context).cardTitle),
        const SizedBox(height: 6),
        picker,
        const SizedBox(height: 6),
        Text(l['languageWindowOnly'], style: McwColors.of(context).secondary),
      ],
    );
  }
}
