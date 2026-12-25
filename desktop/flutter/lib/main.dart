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
import 'observation_view.dart';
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
  Color get tint => _c.accentSoft;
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
    overview => Icons.dashboard_outlined,
    controls => Icons.shield_outlined,
    history => Icons.history_outlined,
    settings => Icons.tune_outlined,
    diagnostics => Icons.monitor_heart_outlined,
    about => Icons.info_outline,
  };
}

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

  static const window = MethodChannel('miccamwatch/window');
  static final ThemeData _lightTheme = buildMcwTheme(false);
  static final ThemeData _darkTheme = buildMcwTheme(true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isWindows && widget.windowsAppsDark != null) {
      window.setMethodCallHandler((call) async {
        if (call.method == 'systemAppsDark' && call.arguments is bool) {
          _systemThemeChanged(call.arguments as bool);
        }
      });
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

  void _changed() {
    if (!mounted || closing) return;
    microphoneCommands.update(
      session.snapshot?.controls ?? const <String, dynamic>{},
      session.sequence ?? 0,
      session.transportLive,
    );
    preferenceCommands.update(
      session.snapshot?.preferences ?? const PreferenceView.unavailable(),
      session.snapshot?.controls['session'] as String? ?? '',
      session.sequence ?? 0,
      session.transportLive,
    );
    consultation.update(
      session.snapshot?.consultation ?? const ConsultationView.unavailable(),
      session.snapshot?.controls['session'] as String? ?? '',
      session.sequence ?? 0,
      session.transportLive,
      operational: session.snapshot?.engine['mode'] == 'operational',
    );
    final values = preferenceCommands.view?.values;
    final appearance = values?.desktopAppearance;
    if (values != null && appearance == null) advanced = true;
    if (appearance != null) {
      final previouslyDark = dark;
      if (session.snapshot?.engine['mode'] == 'operational' ||
          widget.initialTheme == 'system' ||
          _explicitThemeChanged) {
        themeMode = appearance.theme;
      }
      advanced = appearance.advanced;
      if (!restoredPage) {
        restoredPage = true;
        final savedPage = AppPage.values.byName(appearance.lastPage);
        page = pendingPage ?? (_pageAvailable(savedPage) ? savedPage : AppPage.overview);
      }
      if (previouslyDark != dark || (Platform.isMacOS && _frameMode != themeMode)) {
        unawaited(_frameTheme());
      }
      _savePage();
      _loadCurrentPage();
    }
    setState(() {});
  }

  Future<void> _close() async {
    if (closing) return;
    closing = true;
    clock.cancel();
    await input.close();
    await _output;
    exit(0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isWindows && widget.windowsAppsDark != null) {
      window.setMethodCallHandler(null);
    }
    qualification?.dispose();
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
      setState(() {});
      unawaited(_frameTheme());
    }
  }

  void _systemThemeChanged(bool value) {
    if (!mounted || windowsAppsDark == value) return;
    windowsAppsDark = value;
    if (themeMode == 'system') {
      setState(() {});
      unawaited(_frameTheme());
    }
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
    if (destination == null || !preferenceCommands.canChange(PreferenceKey.desktopAppearance)) {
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
    if (known == null || !preferenceCommands.canChange(PreferenceKey.desktopAppearance)) {
      return;
    }
    if (theme != null) _explicitThemeChanged = true;
    final next = (
      theme: theme ?? known.theme,
      advanced: showAdvanced ?? known.advanced,
      lastPage: lastPage ?? known.lastPage,
      onboardingSeen: onboardingSeen ?? known.onboardingSeen,
    );
    unawaited(preferenceCommands.request(PreferenceKey.desktopAppearance, next));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = dark ? McwColors.darkPalette : McwColors.light;
    final snapshot = session.snapshot;
    final locale = languageOverride ?? snapshot?.locale ?? 'en';
    final l = Labels(locale);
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
    final titles = {for (final destination in AppPage.values) destination: l[destination.name]};
    final pages = AppPage.values.where(_pageAvailable);
    final canChangeAppearance = preferenceCommands.canChange(PreferenceKey.desktopAppearance);
    final welcome = preferenceCommands.view?.values?.desktopAppearance?.onboardingSeen == false;
    final engineModeKey = snapshot?.engine['mode'] == 'read_only_development'
        ? 'readOnly'
        : snapshot?.engine['mode'] == 'controlled_development'
            ? 'controlled'
            : snapshot?.engine['mode'] == 'settings_development'
                ? 'settingsDevelopment'
                : 'hybrid';

    return MaterialApp(
      title: 'MicCamWatch',
      debugShowCheckedModeBanner: false,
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
            body: LayoutBuilder(builder: (context, constraints) {
              final compact = constraints.maxWidth < McwSize.sidebarBreakpoint;
              final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final sidebarWidth = compact
                  ? McwSize.sidebarCompactWidth
                  : (McwSize.sidebarWidth * textScale.clamp(1.0, 1.32))
                      .clamp(McwSize.sidebarWidth,
                          (constraints.maxWidth * 0.30).clamp(McwSize.sidebarWidth, 250.0));
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Sidebar(
                    colors: c,
                    width: sidebarWidth,
                    compact: compact,
                    pages: pages,
                    titles: titles,
                    selected: page,
                    onSelect: _selectPage,
                    footerText: advanced && !compact && snapshot != null
                        ? '${l[snapshot.engine['state'] as String]} · v${snapshot.engine['version']}'
                        : null,
                    footerTone: snapshot?.engine['state'] == 'healthy' && session.isLive
                        ? McwStatusTone.protected
                        : McwStatusTone.warning,
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      key: ValueKey(page),
                      padding: EdgeInsets.all(
                        compact ? McwSpace.pagePaddingCompact : McwSpace.pagePadding,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: McwSize.maxContentWidth),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _PageHeader(
                                title: titles[page]!,
                                themeMode: themeMode,
                                dark: dark,
                                canChangeAppearance: canChangeAppearance,
                                labels: l,
                                onSelectTheme: (value) => _setAppearance(theme: value),
                                themeLabel: _themeLabel,
                                statusBadge: (session.isLive && sequence != 0)
                                    ? (advanced
                                        ? McwStatusBadge(
                                            label: l[session.state.name],
                                            tone: McwStatusTone.protected,
                                            icon: Icons.circle,
                                            compact: true,
                                          )
                                        : null)
                                    : (advanced
                                        ? McwStatusBadge(
                                            label: l[sequence == 0 ? 'connecting' : session.state.name],
                                            tone: McwStatusTone.warning,
                                            icon: Icons.warning_amber_outlined,
                                            compact: true,
                                          )
                                        : null),
                              ),
                              if (welcome && page == AppPage.overview) ...[
                                const SizedBox(height: McwSpace.sm),
                                OutlinedButton.icon(
                                  style: mcwCompactButtonStyle(context),
                                  onPressed: () => _welcome(context, l),
                                  icon: const Icon(Icons.help_outline, size: McwSize.iconSm),
                                  label: Text(l['firstRun']),
                                ),
                              ],
                              if (advanced && (session.error != null || snapshot != null)) ...[
                                const SizedBox(height: McwSpace.sm),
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
                                const SizedBox(height: McwSpace.sm),
                                McwNoticeBanner(
                                  text: l[sequence == null || sequence == 0
                                      ? 'waitingForMonitoring'
                                      : session.state.name],
                                  tone: McwStatusTone.warning,
                                ),
                              ],
                              const SizedBox(height: McwSpace.sectionGap),
                              if (page == AppPage.overview) ..._overview(c, l, snapshot),
                              if (page == AppPage.controls) ...[
                                if (advanced && snapshot != null) ...[
                                  ObservationSessionPanel(
                                    client: consultation,
                                    locale: locale,
                                    status: snapshot.observationSession,
                                  ),
                                  const SizedBox(height: McwSpace.cardGap),
                                ],
                                NativeToolsPanel(
                                  client: consultation,
                                  locale: locale,
                                  accesses: advanced ? snapshot?.accesses ?? const [] : const [],
                                ),
                              ],
                              if (page == AppPage.history)
                                HistoryPanel(
                                  client: consultation,
                                  locale: locale,
                                  advanced: advanced,
                                ),
                              if (page == AppPage.settings)
                                ..._settings(context, c, l, locale, snapshot, canChangeAppearance),
                              if (page == AppPage.diagnostics) ...[
                                DetailedDiagnosticsPanel(client: consultation, locale: locale),
                                const SizedBox(height: McwSpace.sectionGap),
                                McwSectionHeader(title: l['reportLive']),
                                ..._diagnostics(c, l, snapshot),
                              ],
                              if (page == AppPage.about) ..._about(c, l, snapshot),
                              if (advanced) ...[
                                const SizedBox(height: McwSpace.sectionGap),
                                Divider(color: c.borderSubtle, height: 1),
                                const SizedBox(height: McwSpace.sm),
                                Text(l['limits'], style: c.caption),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: McwSpace.lg,
                                  runSpacing: 4,
                                  children: [
                                    _LocalClockText(label: l['clock'], style: c.numeric.copyWith(fontSize: 11, color: c.textMuted)),
                                    Text(
                                      '${l['lastUpdate']}: ${session.receivedAt == null ? '—' : _time(session.receivedAt!)}',
                                      style: c.numeric.copyWith(fontSize: 11, color: c.textMuted),
                                    ),
                                    if (snapshot != null)
                                      Text(
                                        '${l['observedAt']}: ${snapshot.data['observed_at']} · #${snapshot.sequence}',
                                        style: c.numeric.copyWith(fontSize: 11, color: c.textMuted),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }),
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
    bool matches(List<String> keys) =>
        search.isEmpty || keys.any((key) => l[key].toLowerCase().contains(search));
    final monochrome = preferenceCommands.view?.values?.monochromeIcons;

    return [
      TextFormField(
        key: const ValueKey('settings.search'),
        initialValue: settingsSearch,
        style: c.body,
        decoration: InputDecoration(
          hintText: l['settingsSearch'],
          prefixIcon: const Icon(Icons.search, size: McwSize.iconMd),
          prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 32),
        ),
        onChanged: (value) => setState(() => settingsSearch = value),
      ),
      const SizedBox(height: McwSpace.cardGap),
      if (matches([
        'appearanceTheme',
        'interfaceLanguage',
        'interfaceMode',
        'simpleMode',
        'advancedMode',
        'firstRun',
        'resetAppearance',
        'monochromeIcons',
      ])) ...[
        McwSurface(
          padding: const EdgeInsets.symmetric(horizontal: McwSpace.panelPadding, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              McwSettingRow(
                title: l['appearanceTheme'],
                showDivider: true,
                control: Wrap(
                  spacing: 6,
                  runSpacing: 4,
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
                  runSpacing: 4,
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
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(l['monochromeIcons'], style: c.body.copyWith(fontWeight: FontWeight.w500)),
                  value: monochrome,
                  onChanged: preferenceCommands.canChange(PreferenceKey.monochromeIcons)
                      ? (value) => preferenceCommands.request(PreferenceKey.monochromeIcons, value)
                      : null,
                ),
              Divider(color: c.borderSubtle, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      style: mcwCompactButtonStyle(context),
                      onPressed: () => _welcome(context, l),
                      icon: const Icon(Icons.help_outline, size: McwSize.iconSm),
                      label: Text(l['firstRun']),
                    ),
                    OutlinedButton.icon(
                      style: mcwCompactButtonStyle(context),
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
                      icon: const Icon(Icons.restart_alt, size: McwSize.iconSm),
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
      if (matches(['autostartTitle'])) ...[
        AutostartPanel(client: consultation, locale: locale),
        const SizedBox(height: McwSpace.cardGap),
      ],
      if (matches(['checkUpdates', 'automaticUpdates', 'latestCompatible'])) ...[
        _updates(context, c, l, snapshot?.engine['version'] as String?),
        const SizedBox(height: McwSpace.cardGap),
      ],
      if (matches(['notifications', 'history', if (advanced) 'profile', 'sound', 'protection']))
        PreferencesPanel(
          client: preferenceCommands,
          locale: locale,
          advanced: advanced,
          nativePlatform: snapshot?.engine['platform'] as String?,
        ),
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
            padding: const EdgeInsets.all(McwSpace.panelPadding),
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
                        style: mcwCompactButtonStyle(context),
                        icon: const Icon(Icons.sync, size: McwSize.iconSm),
                        label: Text(l['checkUpdates']),
                        onPressed: consultation.canRequest ? _checkUpdates : null,
                      ),
                    ],
                  ),
                ),
                if (automatic != null) ...[
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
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
                    '${l['releaseCheckedAt']}: ${lastCheck.toUtc().toIso8601String()}',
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
                    const SizedBox(height: 8),
                    FilledButton(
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
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l['yes'])),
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
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(l[key]),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l['done'])),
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
    const SizedBox(height: McwSpace.sectionGap),
    McwSectionHeader(title: l['applications']),
    McwSurface(
      padding: const EdgeInsets.symmetric(horizontal: McwSpace.panelPadding, vertical: 8),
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
                : Icons.remove_circle_outline;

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

    return McwSurface(
      padding: const EdgeInsets.all(McwSpace.panelPadding),
      borderColor: isActive ? c.activeBorder : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              McwResourceIcon(icon: badgeIcon, tone: statusTone),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l[name], style: c.cardTitle),
                    const SizedBox(height: 1),
                    Text(coverageText, style: c.secondary),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: McwSpace.md),
          McwStatusBadge(
            label: l[activity == 'ready' ? 'readyUnconfirmed' : activity],
            tone: statusTone,
            icon: activityIcon,
          ),
          if (advanced && resource != null) ...[
            const SizedBox(height: McwSpace.sm),
            Wrap(
              spacing: McwSpace.md,
              runSpacing: 2,
              children: [
                Text(
                  '${l['confidence']}: ${l[resource['confidence'] as String? ?? 'unknown']}',
                  style: c.secondary,
                ),
                Text(
                  '${l['active']}: ${resource['active_count']} · ${l['ready']}: ${resource['ready_count']}',
                  style: c.numeric,
                ),
              ],
            ),
          ],
          const SizedBox(height: McwSpace.md),
          Divider(color: c.borderSubtle, height: 1),
          const SizedBox(height: 10),
          McwStatusBadge(
            label: l[protectionLabel],
            tone: protectionTone,
            icon: protectionIcon,
            compact: true,
          ),
          if (advanced) ...[
            const SizedBox(height: McwSpace.sm),
            McwKeyValueRow(
              label: l['requested'],
              value: _truth(l, protection?['requested']),
            ),
            const SizedBox(height: 2),
            McwKeyValueRow(
              label: l['guard'],
              value: _truth(l, protection?['service_active']),
            ),
          ],
          if (needsAttention) ...[
            const SizedBox(height: 6),
            Text(
              l[advanced ? 'guardMissing' : 'protectionNeedsAttention'],
              style: c.secondary.copyWith(color: c.warning),
            ),
          ],
          if (!advanced && snapshot != null) ...[
            if (equalizeHeight) const Spacer(),
            const SizedBox(height: McwSpace.md),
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
      padding: const EdgeInsets.symmetric(horizontal: McwSpace.panelPadding, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (snapshot == null || snapshot.collectors.isEmpty)
            McwEmptyState(icon: Icons.sensors_off_outlined, message: l['noEvidence']),
          if (snapshot != null)
            for (var i = 0; i < snapshot.collectors.length; i++) ...[
              if (i > 0) Divider(color: c.borderSubtle, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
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
      padding: const EdgeInsets.symmetric(horizontal: McwSpace.panelPadding, vertical: 6),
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
                padding: const EdgeInsets.symmetric(vertical: 8),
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

  List<Widget> _about(McwColors c, Labels l, wire.Snapshot? snapshot) => [
    McwSurface(
      padding: const EdgeInsets.all(McwSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Image.asset(
                'assets/miccamwatch.png',
                width: 36,
                height: 36,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: McwSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          snapshot?.engine['mode'] == 'operational'
                              ? 'MicCamWatch · ${snapshot?.engine['version'] ?? '—'}'
                              : 'MicCamWatch · ${snapshot?.engine['version'] ?? '—'} · ${l['development']}',
                          style: c.sectionTitle,
                        ),
                      ],
                    ),
                    if (advanced) ...[
                      const SizedBox(height: 2),
                      Text(l['hybrid'], style: c.secondary),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: McwSpace.md),
          Divider(color: c.borderSubtle, height: 1),
          const SizedBox(height: McwSpace.md),
          Text(
            advanced ? l['aboutArchitecture'] : l['welcomeBackground'],
            style: c.body.copyWith(color: c.textSecondary),
          ),
          if (snapshot?.engine['version'] == '0.23.0') ...[
            const SizedBox(height: McwSpace.xs),
            ExpansionTile(
              title: Text(l['whatsNew'], style: c.bodyStrong),
              children: [Text(l['whatsNew0230'], style: c.secondary)],
            ),
          ],
          if (advanced) ...[
            const SizedBox(height: McwSpace.sm),
            Text(
              'IPC ${wire.protocolVersion} · ${l['aboutBoundary']}',
              style: c.numeric.copyWith(fontSize: 11.5, color: c.textMuted),
            ),
          ],
        ],
      ),
    ),
  ];
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.colors,
    required this.width,
    required this.compact,
    required this.pages,
    required this.titles,
    required this.selected,
    required this.onSelect,
    this.footerText,
    required this.footerTone,
  });

  final McwColors colors;
  final double width;
  final bool compact;
  final Iterable<AppPage> pages;
  final Map<AppPage, String> titles;
  final AppPage selected;
  final ValueChanged<AppPage> onSelect;
  final String? footerText;
  final McwStatusTone footerTone;

  @override
  Widget build(BuildContext context) {
    final c = colors;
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
              padding: EdgeInsets.fromLTRB(compact ? 8 : 10, 14, compact ? 8 : 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'MicCamWatch',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                                color: c.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  for (final destination in pages)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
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
                ],
              ),
            ),
          ),
          if (footerText != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.borderSubtle)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: c.toneColors(footerTone).$2,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      footerText!,
                      style: c.numeric.copyWith(fontSize: 11, color: c.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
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
                    ? const EdgeInsets.symmetric(horizontal: 4, vertical: 6)
                    : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: McwRadius.controlBorder),
              ),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (selected) return c.accentSoft;
                if (states.contains(WidgetState.hovered)) return c.surfaceHover;
                return Colors.transparent;
              }),
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (selected) return c.accent;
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
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.2,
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
            top: 8,
            bottom: 8,
            child: IgnorePointer(
              child: Container(
                width: 2.5,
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
    required this.themeMode,
    required this.dark,
    required this.canChangeAppearance,
    required this.labels,
    required this.onSelectTheme,
    required this.themeLabel,
    this.statusBadge,
  });

  final String title;
  final String themeMode;
  final bool dark;
  final bool canChangeAppearance;
  final Labels labels;
  final ValueChanged<String> onSelectTheme;
  final String Function(String) themeLabel;
  final Widget? statusBadge;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(title, style: c.pageTitle),
              ?statusBadge,
            ],
          ),
        ),
        const SizedBox(width: McwSpace.sm),
        Semantics(
          identifier: 'theme.toggle',
          value: labels[themeLabel(themeMode)],
          child: PopupMenuButton<String>(
            key: const ValueKey('theme.toggle'),
            enabled: canChangeAppearance,
            tooltip: labels['appearanceTheme'],
            initialValue: themeMode,
            constraints: const BoxConstraints(minWidth: 140),
            icon: Icon(
              dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
              size: McwSize.iconLg,
            ),
            onSelected: onSelectTheme,
            itemBuilder: (_) => [
              for (final value in desktopThemes)
                CheckedPopupMenuItem(
                  value: value,
                  checked: themeMode == value,
                  height: 32,
                  child: Semantics(
                    selected: themeMode == value,
                    child: Text(labels[themeLabel(value)], style: c.body),
                  ),
                ),
            ],
          ),
        ),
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: McwRadius.controlBorder,
        border: Border.all(color: c.borderSubtle),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(modeLabel, style: c.secondary.copyWith(color: c.textPrimary, fontWeight: FontWeight.w600)),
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
    final l = Labels(value ?? nativeLocale);
    final labelText = value == null
        ? '${l['languageFromEngine']} (${languages[nativeLocale] ?? nativeLocale})'
        : languages[value]!;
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
              ),
            ),
          ),
      ],
      builder: (context, controller, child) => Semantics(
        identifier: 'preferences.language',
        child: OutlinedButton.icon(
          style: mcwCompactButtonStyle(context),
          onPressed: () => controller.isOpen ? controller.close() : controller.open(),
          icon: const Icon(Icons.language, size: McwSize.iconSm),
          label: Text(labelText),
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
