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
void timing(String stage) => emit({'type': 'timing', 'stage': stage, 'elapsed_ms': _started.elapsedMilliseconds});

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
  runApp(MicCamWatchApp(initialTheme: desktopThemes.contains(theme) ? theme : 'system',
    windowsAppsDark: arguments.contains('--windows-apps-dark') ? true
      : arguments.contains('--windows-apps-light') ? false : null));
  WidgetsBinding.instance.addPostFrameCallback((_) => timing('first_frame'));
}

class Palette {
  const Palette(this.dark);
  final bool dark;
  Color get background => Color(dark ? 0xFF111A17 : 0xFFF4F6F5);
  Color get card => Color(dark ? 0xFF1C2822 : 0xFFFFFFFF);
  Color get text => Color(dark ? 0xFFEAF2ED : 0xFF172720);
  Color get secondary => Color(dark ? 0xFFADBCB3 : 0xFF53675D);
  Color get border => Color(dark ? 0xFF31433A : 0xFFDDE5E0);
  Color get accent => Color(dark ? 0xFF66D5AD : 0xFF167454);
  Color get tint => Color(dark ? 0xFF233C30 : 0xFFE7F2EC);
  Color get warning => Color(dark ? 0xFFE3C991 : 0xFF76551A);
  Color get warningTint => Color(dark ? 0xFF3A311B : 0xFFFCF3DF);
  Color get danger => Color(dark ? 0xFFFF8A80 : 0xFFC62828);
  Color get dangerTint => Color(dark ? 0xFF3E2020 : 0xFFFDECEC);
  TextStyle type(double size, {bool muted = false, bool bold = false}) => TextStyle(
    fontSize: size, height: 1.35, color: muted ? secondary : text,
    fontWeight: bold ? FontWeight.w600 : FontWeight.w400);
}

enum AppPage {
  overview, controls, history, settings, diagnostics, about;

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
  final session = wire.SnapshotSession(onInvalidFrame: UiQualification.enabled
    ? (error) => stderr.writeln('MCW_FLUTTER_FRAME_REJECTED ${jsonEncode({
        'reason': error is FormatException ? error.message : error.runtimeType.toString(),
      })}') : null);
  late final wire.SnapshotInput input;
  late final MicrophoneCommandClient microphoneCommands;
  late final PreferenceCommandClient preferenceCommands;
  late final ConsultationClient consultation;
  late final Timer clock;
  UiQualification? qualification;
  late String themeMode = widget.dark == null ? widget.initialTheme : widget.dark! ? 'dark' : 'light';
  late bool? windowsAppsDark = widget.windowsAppsDark;
  bool _explicitThemeChanged = false;
  bool get dark => themeMode == 'dark' || (themeMode == 'system' &&
      (windowsAppsDark ?? (WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark)));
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
  static const window = MethodChannel('miccamwatch/window');
  static final ThemeData _lightTheme = _buildTheme(false);
  static final ThemeData _darkTheme = _buildTheme(true);

  static ThemeData _buildTheme(bool dark) {
    final c = Palette(dark);
    return ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      fontFamily: Platform.isWindows ? 'Segoe UI' : null,
      scaffoldBackgroundColor: c.background,
      cardColor: c.card,
      dividerColor: c.border,
      colorScheme: ColorScheme.fromSeed(
        seedColor: c.accent,
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
      splashFactory: NoSplash.splashFactory,
      focusColor: c.accent.withValues(alpha: 0.25),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: c.accent, width: 2)),
      ),
      cardTheme: CardThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      useMaterial3: true,
    );
  }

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
    input = wire.SnapshotInput(widget.inputStream ?? stdin, session, onSnapshot: () {
      if (!receivedTiming && (session.sequence ?? 0) > 0) {
        receivedTiming = true;
        if (widget.sendCommandOverride == null) timing('snapshot_received');
      }
    }, onDone: widget.onTransportDone ?? _close);
    WidgetsBinding.instance.addPostFrameCallback((_) => _frameTheme());
    if (UiQualification.enabled) {
      qualification = UiQualification(
        queries: consultation, preferences: preferenceCommands,
        live: () => ready && session.transportLive, closing: () => closing || !mounted,
        observedPids: () => (session.snapshot?.accesses ?? const <Map<String, dynamic>>[])
          .map((access) => access['pid']).whereType<int>().where((pid) => pid > 1).toSet().toList(),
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
          'view_resource': viewResource, 'view_minimum_risk': viewMinimumRisk,
          'view_include_ready': viewIncludeReady,
        },
      );
      unawaited(qualification!.run());
    }
  }

  void _changed() {
    if (!mounted || closing) return;
    microphoneCommands.update(session.snapshot?.controls ?? const <String, dynamic>{},
        session.sequence ?? 0, session.transportLive);
    preferenceCommands.update(
        session.snapshot?.preferences ?? const PreferenceView.unavailable(),
        session.snapshot?.controls['session'] as String? ?? '',
        session.sequence ?? 0, session.transportLive);
    // Collector freshness controls observation claims, not the authenticated
    // history/diagnostic/startup channel. Rust still authorizes every request.
    consultation.update(
        session.snapshot?.consultation ?? const ConsultationView.unavailable(),
        session.snapshot?.controls['session'] as String? ?? '',
        session.sequence ?? 0, session.transportLive,
        operational: session.snapshot?.engine['mode'] == 'operational');
    final values = preferenceCommands.view?.values;
    final appearance = values?.desktopAppearance;
    if (values != null && appearance == null) advanced = true;
    if (appearance != null) {
      final previouslyDark = dark;
      if (session.snapshot?.engine['mode'] == 'operational' || widget.initialTheme == 'system' ||
          _explicitThemeChanged) {
        themeMode = appearance.theme;
      }
      advanced = appearance.advanced;
      if (!restoredPage) {
        restoredPage = true;
        final savedPage = AppPage.values.byName(appearance.lastPage);
        page = pendingPage ?? (_pageAvailable(savedPage) ? savedPage : AppPage.overview);
      }
      if (previouslyDark != dark || (Platform.isMacOS && _frameMode != themeMode)) unawaited(_frameTheme());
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
    // The disposable process must not leave an engine behind after parent EOF.
    exit(0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isWindows && widget.windowsAppsDark != null) window.setMethodCallHandler(null);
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
      try { await window.invokeMethod<void>('setTheme', Platform.isMacOS ? themeMode : dark); }
      on PlatformException { /* Unsupported frame styling is non-fatal. */ }
      on MissingPluginException { /* Other runners keep their native frame. */ }
    }
  }

  String? _frameMode;

  bool _pageAvailable(AppPage destination) =>
    advanced || (destination != AppPage.controls && destination != AppPage.diagnostics);

  void _selectPage(AppPage destination) {
    if (page == destination) return;
    setState(() { page = destination; pendingPage = destination; });
    _savePage();
    _loadCurrentPage();
  }

  bool historyVisited = false;
  String? overviewControlsSession;

  void _loadCurrentPage() {
    if (!ready || !consultation.canRequest) return;
    if (page != AppPage.history) historyVisited = false;
    if (page != AppPage.overview) overviewControlsSession = null;
    if (page == AppPage.overview && !advanced && consultation.operational &&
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
    if (destination == null || !preferenceCommands.canChange(PreferenceKey.desktopAppearance)) return;
    pendingPage = null;
    _setAppearance(lastPage: destination.name);
  }

  void _setAppearance({String? theme, bool? showAdvanced, String? lastPage, bool? onboardingSeen}) {
    final known = preferenceCommands.view?.values?.desktopAppearance;
    if (known == null || !preferenceCommands.canChange(PreferenceKey.desktopAppearance)) return;
    if (theme != null) _explicitThemeChanged = true;
    final next = (theme: theme ?? known.theme, advanced: showAdvanced ?? known.advanced,
      lastPage: lastPage ?? known.lastPage, onboardingSeen: onboardingSeen ?? known.onboardingSeen);
    unawaited(preferenceCommands.request(PreferenceKey.desktopAppearance, next));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = Palette(dark);
    final snapshot = session.snapshot;
    final locale = languageOverride ?? snapshot?.locale ?? 'en';
    final l = Labels(locale);
    final sequence = snapshot?.sequence;
    // Ready acknowledges a rendered, validated frame, not collector freshness.
    // An old observation must remain visibly unknown, not prevent UI startup.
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
    return MaterialApp(
      title: 'MicCamWatch', debugShowCheckedModeBanner: false,
      themeAnimationDuration: Duration.zero,
      theme: dark ? _darkTheme : _lightTheme,
      locale: Locale(locale),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('en'), Locale('fr'), Locale('de'), Locale('es'),
        Locale('ja'), Locale('zh'), Locale('ru')],
      home: CallbackShortcuts(bindings: {
        const SingleActivator(LogicalKeyboardKey.home, alt: true): () => _selectPage(AppPage.overview),
        const SingleActivator(LogicalKeyboardKey.keyH, alt: true): () => _selectPage(AppPage.history),
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () => _selectPage(AppPage.settings),
        const SingleActivator(LogicalKeyboardKey.comma, meta: true): () => _selectPage(AppPage.settings),
      }, child: Focus(autofocus: true, child: Scaffold(body: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < 680;
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final sidebarWidth = compact
            ? 76.0
            : (180.0 * textScale.clamp(1.0, 1.35))
                .clamp(180.0, (constraints.maxWidth * 0.32).clamp(180.0, 240.0));
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(width: sidebarWidth, padding: const EdgeInsets.fromLTRB(12, 22, 12, 16),
          decoration: BoxDecoration(color: c.card, border: Border(right: BorderSide(color: c.border))),
          child: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(left: 8), child: Row(children: [
              Image.asset('assets/miccamwatch.png', width: 28, height: 28, excludeFromSemantics: true),
              if (!compact) ...[
                const SizedBox(width: 7),
                Expanded(child: Text('MicCamWatch', style: c.type(15, bold: true),
                  maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
            ])),
            const SizedBox(height: 26),
            for (final destination in pages) Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Tooltip(message: titles[destination]!, excludeFromSemantics: true, child: Semantics(
                identifier: 'navigation.${destination.name}',
                selected: page == destination,
                child: TextButton(
                  key: ValueKey('navigation.${destination.name}'),
                  style: TextButton.styleFrom(alignment: compact ? Alignment.center : Alignment.centerLeft,
                    padding: const EdgeInsets.all(12),
                    foregroundColor: page == destination ? c.accent : c.secondary,
                    backgroundColor: page == destination ? c.tint : Colors.transparent,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                  onPressed: () => _selectPage(destination),
                  child: compact ? Icon(destination.icon, semanticLabel: titles[destination], size: 18)
                    : Row(children: [
                      Icon(destination.icon, size: 18),
                      const SizedBox(width: 10), Expanded(child: Text(titles[destination]!)),
                    ]))))),
          ]))),
        Expanded(child: SingleChildScrollView(key: ValueKey(page),
          padding: EdgeInsets.all(compact ? 14 : 26),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: double.infinity, child: Wrap(
              alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16, runSpacing: 8, children: [Text(titles[page]!, style: c.type(27, bold: true)),
                Semantics(identifier: 'theme.toggle', value: l[_themeLabel(themeMode)], child: PopupMenuButton<String>(
                  key: const ValueKey('theme.toggle'), enabled: canChangeAppearance,
                  tooltip: l['appearanceTheme'], initialValue: themeMode,
                  icon: Icon(dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined),
                  onSelected: (value) => _setAppearance(theme: value),
                  itemBuilder: (_) => [for (final value in desktopThemes)
                    CheckedPopupMenuItem(value: value, checked: themeMode == value,
                      child: Semantics(selected: themeMode == value, child: Text(l[_themeLabel(value)])))],
                )),
            ])),
            const SizedBox(height: 10),
            if (welcome && page == AppPage.overview) Align(alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(onPressed: () => _welcome(context, l),
                icon: const Icon(Icons.help_outline), label: Text(l['firstRun']))),
            if (advanced || !session.isLive || sequence == 0) _panel(c, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (advanced) ...[
              Text(l[snapshot?.engine['mode'] == 'read_only_development' ? 'readOnly'
                  : snapshot?.engine['mode'] == 'controlled_development' ? 'controlled'
                  : snapshot?.engine['mode'] == 'settings_development' ? 'settingsDevelopment' : 'hybrid'],
                style: c.type(14, bold: true)),
              const SizedBox(height: 4),
              ],
              Text(l[!advanced && (sequence == null || sequence == 0) ? 'waitingForMonitoring'
                  : sequence == 0 ? 'connecting' : session.state.name],
                style: c.type(13).copyWith(color: session.isLive && sequence != 0 ? c.accent : c.warning)),
              if (advanced && session.error != null) Text(session.error!, style: c.type(12, muted: true)),
              if (advanced && snapshot != null) Text('${l['reportVersion']} ${snapshot.engine['version']} · ${snapshot.engine['platform']} · ${l[snapshot.engine['state'] as String]}', style: c.type(12, muted: true)),
              if (advanced && snapshot?.engine['detail'] != null) Text(snapshot!.engine['detail'] as String, style: c.type(12, muted: true)),
            ])),
            const SizedBox(height: 14),
            if (page == AppPage.overview) ..._overview(c, l, snapshot),
            if (page == AppPage.controls) ...[
              if (advanced && snapshot != null) ...[
                ObservationSessionPanel(client: consultation, locale: locale,
                  status: snapshot.observationSession),
                const SizedBox(height: 16),
              ],
              NativeToolsPanel(client: consultation,
                locale: locale, accesses: advanced ? snapshot?.accesses ?? const [] : const []),
            ],
            if (page == AppPage.history) HistoryPanel(client: consultation, locale: locale, advanced: advanced),
            if (page == AppPage.settings) ...[
              ..._settings(context, l, locale, snapshot, canChangeAppearance),
            ],
            if (page == AppPage.diagnostics) ...[
              DetailedDiagnosticsPanel(client: consultation, locale: locale),
              const SizedBox(height: 20),
              Text(l['reportLive'], style: c.type(20, bold: true)),
              const SizedBox(height: 12),
              ..._diagnostics(c, l, snapshot),
            ],
            if (page == AppPage.about) ..._about(c, l, snapshot),
            const SizedBox(height: 14),
            if (advanced) Text(l['limits'], style: c.type(12, muted: true)),
            const SizedBox(height: 12),
            Wrap(spacing: 18, runSpacing: 5, children: [
              if (advanced) _LocalClockText(label: l['clock'], style: c.type(11, muted: true)),
              if (advanced) Text('${l['lastUpdate']}: ${session.receivedAt == null ? '—' : _time(session.receivedAt!)}', style: c.type(12, muted: true)),
              if (advanced && snapshot != null) Text('${l['observedAt']}: ${snapshot.data['observed_at']} · #${snapshot.sequence}', style: c.type(11, muted: true)),
            ]),
          ]))))),
      ]); })))),
    );
  }

  String _themeLabel(String value) => value == 'system' ? 'systemTheme' : value;

  List<Widget> _settings(BuildContext context, Labels l, String locale,
      wire.Snapshot? snapshot, bool editable) {
    final search = settingsSearch.trim().toLowerCase();
    bool matches(List<String> keys) => search.isEmpty || keys.any((key) => l[key].toLowerCase().contains(search));
    return [
      TextFormField(key: const ValueKey('settings.search'), initialValue: settingsSearch,
        decoration: InputDecoration(labelText: l['settingsSearch'], prefixIcon: const Icon(Icons.search)),
        onChanged: (value) => setState(() => settingsSearch = value)),
      const SizedBox(height: 16),
      if (matches(['appearanceTheme', 'interfaceLanguage', 'interfaceMode',
        'simpleMode', 'advancedMode', 'firstRun', 'resetAppearance', 'monochromeIcons'])) ...[
        Text(l['appearanceTheme'], style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final value in desktopThemes)
            ChoiceChip(label: Text(l[_themeLabel(value)]), selected: themeMode == value,
              onSelected: editable ? (selected) { if (selected) _setAppearance(theme: value); } : null),
        ]),
        const SizedBox(height: 14),
        Text(l['interfaceMode'], style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final value in [false, true])
            ChoiceChip(key: ValueKey('settings.mode.$value'),
              label: Text(l[value ? 'advancedMode' : 'simpleMode']), selected: advanced == value,
              onSelected: editable ? (selected) { if (selected) _setAppearance(showAdvanced: value); } : null),
        ]),
        const SizedBox(height: 14),
        InterfaceLanguagePicker(value: languageOverride, nativeLocale: snapshot?.locale ?? 'en',
          onChanged: (value) => setState(() => languageOverride = value)),
        if (preferenceCommands.view?.values?.monochromeIcons case final monochrome?)
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(l['monochromeIcons']),
            value: monochrome, onChanged: preferenceCommands.canChange(PreferenceKey.monochromeIcons)
              ? (value) => preferenceCommands.request(PreferenceKey.monochromeIcons, value) : null),
        Wrap(spacing: 8, children: [
          OutlinedButton(onPressed: () => _welcome(context, l), child: Text(l['firstRun'])),
          OutlinedButton(onPressed: editable ? () async {
            if (await _confirm(context, l, 'resetAppearance') && mounted) {
              _setAppearance(theme: 'system', showAdvanced: false, lastPage: 'overview', onboardingSeen: false);
              setState(() => languageOverride = null);
            }
          } : null, child: Text(l['resetAppearance'])),
        ]),
        const SizedBox(height: 16),
      ],
      if (matches(['autostartTitle'])) AutostartPanel(client: consultation, locale: locale),
      if (matches(['checkUpdates', 'automaticUpdates', 'latestCompatible'])) ...[
        const SizedBox(height: 16),
        _updates(context, l, snapshot?.engine['version'] as String?),
      ],
      if (matches(['notifications', 'history', if (advanced) 'profile', 'sound', 'protection'])) ...[
        const SizedBox(height: 16),
        PreferencesPanel(client: preferenceCommands, locale: locale, advanced: advanced,
          nativePlatform: snapshot?.engine['platform'] as String?),
      ],
    ];
  }

  Widget _updates(BuildContext context, Labels l, String? version) => ListenableBuilder(
    listenable: Listenable.merge([consultation, preferenceCommands]), builder: (context, _) {
      final result = consultation.toolsReport?.releaseCheck;
      final preferences = preferenceCommands.view?.values;
      final automatic = preferences?.automaticUpdates;
      final lastAuto = preferences?.lastAutomaticCheck;
      final lastCheck = result == null || (lastAuto?.isAfter(result.checkedAt) ?? false)
        ? lastAuto : result.checkedAt;
      final previous = result != null && (consultation.toolsStatus.busy || consultation.toolsStale);
      return Card.outlined(child: Padding(padding: const EdgeInsets.all(14), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${l['reportVersion']}: ${version ?? '—'}'),
          if (automatic != null) SwitchListTile(contentPadding: EdgeInsets.zero,
            title: Text(l['automaticUpdates']), value: automatic,
            onChanged: preferenceCommands.canChange(PreferenceKey.automaticUpdates)
              ? (value) => preferenceCommands.request(PreferenceKey.automaticUpdates, value) : null),
          OutlinedButton.icon(icon: const Icon(Icons.sync), label: Text(l['checkUpdates']),
            onPressed: consultation.canRequest ? () => _checkUpdates() : null),
          if (consultation.toolsStatus.busy) const LinearProgressIndicator(),
          if (updateCheckFailed) Text(l['updateCheckFailed']),
          if (previous) Text(l['reportPrevious']),
          if (lastCheck != null) Text('${l['releaseCheckedAt']}: ${lastCheck.toUtc().toIso8601String()}'),
          if (result != null) ...[
            Text('${l['latestCompatible']}: ${result.tag ?? l['noCompatibleRelease']}'),
            if (result.notes.isNotEmpty) ExpansionTile(title: Text(l['whatsNew']),
              children: [SelectableText(result.notes)]),
            if (result.available && !previous && result.url != null)
              FilledButton(onPressed: () => _openRelease(context, l, result.url!),
                child: Text(l['openOfficialRelease'])),
          ],
        ],
      )));
    },
  );

  bool updateCheckFailed = false;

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
      final program = Platform.isWindows && windows != null ? '$windows\\explorer.exe'
        : Platform.isMacOS ? '/usr/bin/open' : '/usr/bin/xdg-open';
      await Process.start(program, [url], mode: ProcessStartMode.detached);
    } on ProcessException {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: SelectableText(url)));
    }
  }

  Future<bool> _confirm(BuildContext context, Labels l, String prompt) async =>
    await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(l[prompt]), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l['no'])),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l['yes'])),
      ],
    )) ?? false;

  Future<void> _welcome(BuildContext context, Labels l) async {
    final done = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(l['firstRun']), content: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final key in ['welcomeObservation', 'welcomeProtection', 'welcomeBackground'])
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(l[key]))],
      )), actions: [FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l['done']))],
    ));
    if (done == true && mounted) _setAppearance(onboardingSeen: true);
  }

  Widget _panel(Palette c, Widget child) => Material(
    color: c.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: c.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      width: double.infinity,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );

  List<Widget> _overview(Palette c, Labels l, wire.Snapshot? snapshot) => [
    if (!session.isLive && snapshot != null) Padding(padding: const EdgeInsets.only(bottom: 10),
      child: Text(l['historical'], style: c.type(13).copyWith(color: c.warning))),
    LayoutBuilder(builder: (context, constraints) {
      final cards = <Widget>[
        for (var i = 0; i < 2; i++) _resource(c, l, wire.resourceNames[i], snapshot, i),
      ];
      if (constraints.maxWidth < 580) return Column(children: [cards[0], const SizedBox(height: 12), cards[1]]);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: cards[0]), const SizedBox(width: 12), Expanded(child: cards[1]),
      ]);
    }),
    const SizedBox(height: 12),
    if (advanced && snapshot?.engine['platform'] == 'windows')
      MicrophoneCommandPanel(client: microphoneCommands, locale: languageOverride ?? snapshot?.locale ?? 'en', snapshot: snapshot),
    const SizedBox(height: 18),
    Text(l['applications'], style: c.type(17, bold: true)),
    const SizedBox(height: 9),
    _panel(c, ObservationView(accesses: session.isLive || advanced ? snapshot?.accesses ?? const [] : const [],
      advanced: advanced, locale: languageOverride ?? snapshot?.locale ?? 'en',
      resource: viewResource, minimumRisk: viewMinimumRisk, includeReady: viewIncludeReady,
      onResource: (value) => setState(() => viewResource = value),
      onMinimumRisk: (value) => setState(() => viewMinimumRisk = value),
      onIncludeReady: (value) => setState(() => viewIncludeReady = value))),
    if (snapshot?.truncated ?? false) Padding(padding: const EdgeInsets.only(top: 10),
      child: Text(l['truncated'], style: c.type(12).copyWith(color: c.warning))),
  ];

  Widget _resource(Palette c, Labels l, String name, wire.Snapshot? snapshot, int index) {
    final resource = snapshot?.resources[index];
    final activity = session.isLive && session.sequence != 0 && resource != null
        ? snapshot!.activity(resource) : 'unknown';
    final protection = session.isLive ? snapshot?.protection(name) : null;
    final protectionState = protection?['state'] as String? ?? 'unknown';
    final protectionLabel = advanced ? protectionState : switch (protectionState) {
      'muted' => 'microphoneIsMuted',
      'unmuted' => 'microphoneNotMuted',
      'mixed' => 'microphonePartlyMuted',
      _ => protectionState,
    };
    final isMic = name == 'microphone';
    final isProtected = protectionState == 'muted' || protectionState == 'blocked';
    final needsAttention = protection?['requested'] == true && protection?['service_active'] != true;
    final isActive = activity == 'active';
    final isUnknown = activity == 'unknown' || needsAttention;
    final badgeBg = isActive ? c.dangerTint : isProtected ? c.tint : isUnknown ? c.warningTint : c.background;
    final badgeFg = isActive ? c.danger : isProtected ? c.accent : isUnknown ? c.warning : c.secondary;
    final badgeIcon = isMic
        ? (isActive ? Icons.mic : isProtected ? Icons.mic_off : Icons.mic_none)
        : (isActive ? Icons.videocam : isProtected ? Icons.videocam_off : Icons.videocam_outlined);
    return _panel(c, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(
            color: badgeBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: badgeFg.withValues(alpha: 0.28)),
          ),
          child: Icon(badgeIcon, color: badgeFg, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(l[name], style: c.type(17, bold: true))),
      ]),
      const SizedBox(height: 14),
      Text(l[activity == 'ready' ? 'readyUnconfirmed' : activity],
        style: c.type(20, bold: true).copyWith(
          color: isActive ? c.danger : isUnknown ? c.warning : c.text)),
      const SizedBox(height: 6),
      Text(advanced
          ? '${l['coverage']}: ${l[resource?['coverage'] as String? ?? 'unavailable']}'
          : l[session.isLive && session.sequence != 0
              ? switch (resource?['coverage']) {
                  'complete' => 'monitoringActive',
                  'incomplete' => 'monitoringPartial',
                  _ => 'monitoringUnavailable',
                } : 'monitoringUnavailable'],
        style: c.type(13, muted: true)),
      if (advanced) Text('${l['confidence']}: ${l[resource?['confidence'] as String? ?? 'unknown']}', style: c.type(12, muted: true)),
      if (advanced && resource != null) Text('${l['active']}: ${resource['active_count']} · ${l['ready']}: ${resource['ready_count']}', style: c.type(12, muted: true)),
      const SizedBox(height: 12),
      Divider(color: c.border, height: 1),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isProtected ? c.tint : needsAttention ? c.warningTint : c.background,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(l[protectionLabel], style: c.type(13, bold: true).copyWith(
          color: isProtected ? c.accent : needsAttention ? c.warning : c.text)),
      ),
      if (advanced) ...[
      const SizedBox(height: 6),
      Text('${l['requested']}: ${_truth(l, protection?['requested'])}',
        style: c.type(12, muted: true)),
      Text('${l['guard']}: ${_truth(l, protection?['service_active'])}',
        style: c.type(12, muted: true)),
      ],
      if (needsAttention)
        Padding(padding: const EdgeInsets.only(top: 6),
          child: Text(l[advanced ? 'guardMissing' : 'protectionNeedsAttention'],
            style: c.type(12).copyWith(color: c.warning))),
      if (!advanced && snapshot != null) ...[
        const SizedBox(height: 14),
        if (name == 'microphone' && snapshot.engine['platform'] == 'windows')
          MicrophoneCommandPanel(client: microphoneCommands,
            locale: languageOverride ?? snapshot.locale, snapshot: snapshot, compact: true)
        else NativeToolsPanel(key: ValueKey('overview.controls.$name'), client: consultation,
          locale: languageOverride ?? snapshot.locale, accesses: const [], resource: name),
      ],
    ]));
  }

  static const _windowsSensorDetail =
      'Windows sensor streaming reports; cameras or capture paths not exposed by this API still rely on privacy intervals. No camera media is opened.';

  List<Widget> _diagnostics(Palette c, Labels l, wire.Snapshot? snapshot) => [
    if (!session.isLive && snapshot != null) Text(l['historical'], style: c.type(13).copyWith(color: c.warning)),
    Text(l['collectors'], style: c.type(17, bold: true)),
    const SizedBox(height: 9),
    _panel(c, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (snapshot == null || snapshot.collectors.isEmpty) Text(l['noEvidence'], style: c.type(13, muted: true)),
      if (snapshot != null) for (final collector in snapshot.collectors) Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${collector['collector']} · ${l[collector['state'] as String]}', style: c.type(13, bold: true)),
          if (collector['detail'] case final String detail) Text(
            detail == _windowsSensorDetail ? l['sensorActivityDetail'] : detail,
            style: c.type(12, muted: true)),
        ])),
    ])),
    if (snapshot != null) ...[
      const SizedBox(height: 12),
      for (final resource in snapshot.resources) Padding(
        padding: const EdgeInsets.only(bottom: 5), child: Text(
          '${l[resource['resource'] as String]} · ${l['coverage']}: ${l[resource['coverage'] as String]} · '
          '${l['confidence']}: ${l[resource['confidence'] as String? ?? 'unknown']}',
          style: c.type(12, muted: true))),
    ],
    const SizedBox(height: 16),
    Text('${l['gaps']}: ${snapshot == null || snapshot.gaps.isEmpty ? '—' : snapshot.gaps.map((name) => l[name]).join(', ')}', style: c.type(13)),
    const SizedBox(height: 16),
    Text(l['protection'], style: c.type(17, bold: true)),
    const SizedBox(height: 9),
    _panel(c, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final name in wire.resourceNames) Padding(padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${l[name]} · ${l[snapshot?.protection(name)['state'] as String? ?? 'unknown']}', style: c.type(13, bold: true)),
          Text('${l['requested']}: ${_truth(l, snapshot?.protection(name)['requested'])} · ${l['guard']}: ${_truth(l, snapshot?.protection(name)['service_active'])}', style: c.type(12, muted: true)),
          if (snapshot?.protection(name)['detail'] != null) Text(snapshot!.protection(name)['detail'] as String, style: c.type(12, muted: true)),
        ])),
    ])),
    if (snapshot != null) for (final detail in snapshot.diagnostics) Padding(
      padding: const EdgeInsets.only(top: 9), child: Text(detail, style: c.type(13))),
    if (snapshot?.truncated ?? false) Text(l['truncated'], style: c.type(12).copyWith(color: c.warning)),
  ];

  List<Widget> _about(Palette c, Labels l, wire.Snapshot? snapshot) => [
    _panel(c, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        snapshot?.engine['mode'] == 'operational'
            ? 'MicCamWatch · ${snapshot?.engine['version'] ?? '—'}'
            : 'MicCamWatch · ${snapshot?.engine['version'] ?? '—'} · ${l['development']}',
        style: c.type(18, bold: true),
      ),
      const SizedBox(height: 12),
      if (advanced) ...[
        Text(l['hybrid'], style: c.type(14, bold: true)),
        const SizedBox(height: 8),
        Text(l['aboutArchitecture'], style: c.type(14, muted: true)),
      ] else Text(l['welcomeBackground'], style: c.type(14, muted: true)),
      if (snapshot?.engine['version'] == '0.23.0') ExpansionTile(
        title: Text(l['whatsNew']), children: [Text(l['whatsNew0230'])]),
      const SizedBox(height: 12),
      if (advanced) Text('IPC ${wire.protocolVersion} · ${l['aboutBoundary']}', style: c.type(12, muted: true)),
    ])),
  ];
}

String _time(DateTime date) => '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}:${date.second.toString().padLeft(2, '0')}';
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
  Widget build(BuildContext context) =>
      Text('${widget.label}: ${_time(_now)}', style: widget.style);
}

/// Presentation only: native CLI/policy language and preferences are never changed.
class InterfaceLanguagePicker extends StatelessWidget {
  const InterfaceLanguagePicker({super.key, required this.value,
    required this.nativeLocale, required this.onChanged});
  final String? value;
  final String nativeLocale;
  final ValueChanged<String?> onChanged;
  static const languages = <String, String>{
    'en': 'English', 'fr': 'Français', 'de': 'Deutsch', 'es': 'Español',
    'ja': '日本語', 'zh': '中文', 'ru': 'Русский',
  };

  @override
  Widget build(BuildContext context) {
    final l = Labels(value ?? nativeLocale);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l['interfaceLanguage'], style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      MenuAnchor(menuChildren: [
        for (final choice in <String?>[null, ...languages.keys])
          Semantics(identifier: 'language.${choice ?? 'engine'}',
            child: MenuItemButton(onPressed: () => onChanged(choice),
              leadingIcon: value == choice ? const Icon(Icons.check, size: 18) : const SizedBox(width: 18),
              child: Text(choice == null ? '${l['languageFromEngine']} (${languages[nativeLocale] ?? nativeLocale})'
                : languages[choice]!))),
      ], builder: (context, controller, child) => Semantics(identifier: 'preferences.language',
        child: OutlinedButton.icon(onPressed: () => controller.isOpen ? controller.close() : controller.open(),
          icon: const Icon(Icons.language, size: 18),
          label: Text(value == null ? '${l['languageFromEngine']} (${languages[nativeLocale] ?? nativeLocale})'
            : languages[value]!)))),
      const SizedBox(height: 8),
      Text(l['languageWindowOnly']),
    ]);
  }
}
