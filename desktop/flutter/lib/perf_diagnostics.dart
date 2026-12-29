import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'labels.dart';
import 'theme/design_tokens.dart';
import 'theme/mcw_components.dart';
import 'theme/mcw_theme.dart';

/// Bounded, opt-in, local-only performance diagnostic recorder.
///
/// Disabled by default (enabled only by explicit user action or `MCW_PERF_DIAG=1`).
/// Collects no audio, video, network traffic, application names, or personal data.
class ThemeSwitchTrace {
  ThemeSwitchTrace({
    required this.id,
    required this.fromTheme,
    required this.toTheme,
    required this.startedAtUs,
  });

  final int id;
  final String fromTheme;
  final String toTheme;
  final int startedAtUs;

  int? dartStateUs;
  int? firstFrameUs;
  int? stabilizedUs;
  int? ipcSentUs;
  int? ipcAcceptedUs;
  int? ipcSettledUs;
  int? interactiveUs;
  int? pendingCommandId;
  String outcome = 'pending';

  double? _ms(int? us) => us == null ? null : double.parse((us / 1000.0).toStringAsFixed(2));

  Map<String, Object?> toJson() => {
        'id': id,
        'from': fromTheme,
        'to': toTheme,
        'dart_state_ms': _ms(dartStateUs),
        'first_frame_ms': _ms(firstFrameUs),
        'stabilized_ms': _ms(stabilizedUs),
        'ipc_sent_ms': _ms(ipcSentUs),
        'ipc_accepted_ms': _ms(ipcAcceptedUs),
        'ipc_settled_ms': _ms(ipcSettledUs),
        'interactive_ms': _ms(interactiveUs),
        'outcome': outcome,
      };
}

class _FrameSample {
  const _FrameSample({
    required this.buildUs,
    required this.rasterUs,
    required this.totalUs,
    required this.duringScroll,
  });

  final int buildUs;
  final int rasterUs;
  final int totalUs;
  final bool duringScroll;
}

class _SnapshotSample {
  const _SnapshotSample({
    required this.atUs,
    required this.bytes,
    required this.decodeUs,
  });

  final int atUs;
  final int bytes;
  final int decodeUs;
}

class PerfDiagnostics extends ChangeNotifier {
  PerfDiagnostics._() {
    if (Platform.environment['MCW_PERF_DIAG'] == '1') {
      _envAutoStart = true;
    }
  }

  static final PerfDiagnostics instance = PerfDiagnostics._();

  static const int maxFrames = 200;
  static const int maxThemeTraces = 30;
  static const int maxSnapshots = 120;
  static const int maxScrollDurations = 60;
  static const Duration maxSessionDuration = Duration(seconds: 60);

  final Stopwatch _clock = Stopwatch()..start();
  bool _envAutoStart = false;
  bool _active = false;
  bool _timingsRegistered = false;
  DateTime? _startedAtUtc;
  DateTime? _stoppedAtUtc;
  Timer? _autoStopTimer;
  int _nextTraceId = 1;
  int _droppedFrames = 0;

  final List<_FrameSample> _frames = [];
  final List<ThemeSwitchTrace> _themeTraces = [];
  final List<_SnapshotSample> _snapshots = [];
  final List<int> _scrollGestureDurationsUs = [];
  final List<int> _scrollInertialDurationsUs = [];
  ThemeSwitchTrace? _activeThemeTrace;

  bool _scrollActive = false;
  bool _scrollInDrag = false;
  int? _scrollGestureStartUs;
  int? _scrollInertiaStartUs;
  double? _lastScrollPixels;
  int _lastNearBoundarySign = 0;
  bool _wasAtTopBoundary = false;
  bool _wasAtBottomBoundary = false;
  int _scrollStarts = 0;
  int _scrollEnds = 0;
  int _scrollDragStarts = 0;
  int _scrollInertialPhases = 0;
  int _scrollTopBoundaryHits = 0;
  int _scrollBottomBoundaryHits = 0;
  int _scrollOverscrollEvents = 0;
  int _scrollOutOfRangeUpdates = 0;
  double _scrollMaxOverscrollPx = 0.0;
  int _scrollBoundaryReversals = 0;
  int _scrollPositionCorrections = 0;
  int _scrollMetricsChanges = 0;
  int _snapshotsDuringScroll = 0;
  int _deferredScrollRebuilds = 0;
  double? _scrollMinRelPos;
  double? _scrollMaxRelPos;
  double? _scrollLastRelPos;

  String _engineVersion = 'unknown';
  String _platform = Platform.operatingSystem;
  String _engineMode = 'unknown';
  String _scrollPhysics = Platform.isMacOS
      ? 'McwMacOsScrollPhysics(clamping)'
      : 'MaterialScrollBehavior(default)';

  bool get active => _active;
  bool get hasData =>
      _frames.isNotEmpty ||
      _themeTraces.isNotEmpty ||
      _snapshots.isNotEmpty ||
      _scrollStarts > 0 ||
      _scrollOverscrollEvents > 0 ||
      _scrollPositionCorrections > 0;
  int get frameCount => _frames.length;
  int get scrollFrameCount => _frames.where((f) => f.duringScroll).length;
  int get themeTraceCount => _themeTraces.length;
  int get snapshotCount => _snapshots.length;
  int get slowFrame16Count => _frames.where((f) => f.totalUs > 16667).length;
  int get slowFrame33Count => _frames.where((f) => f.totalUs > 33333).length;
  int get slowScrollFrame16Count =>
      _frames.where((f) => f.duringScroll && f.totalUs > 16667).length;
  int get slowScrollFrame33Count =>
      _frames.where((f) => f.duringScroll && f.totalUs > 33333).length;
  int get scrollStartCount => _scrollStarts;
  int get scrollBoundaryReversalCount => _scrollBoundaryReversals;
  int get scrollPositionCorrectionCount => _scrollPositionCorrections;
  double get scrollMaxOverscrollPx => _scrollMaxOverscrollPx;

  void maybeAutoStart() {
    if (_envAutoStart && !_active) {
      _envAutoStart = false;
      start(autoStop: false);
    }
  }

  void updateContext({
    String? engineVersion,
    String? platform,
    String? engineMode,
    String? scrollPhysics,
  }) {
    if (engineVersion != null && engineVersion.isNotEmpty) {
      _engineVersion = engineVersion;
    }
    if (platform != null && platform.isNotEmpty) {
      _platform = platform;
    }
    if (engineMode != null && engineMode.isNotEmpty) {
      _engineMode = engineMode;
    }
    if (scrollPhysics != null && scrollPhysics.isNotEmpty) {
      _scrollPhysics = scrollPhysics;
    }
  }

  void _resetScrollCounters() {
    _scrollActive = false;
    _scrollInDrag = false;
    _scrollGestureStartUs = null;
    _scrollInertiaStartUs = null;
    _lastScrollPixels = null;
    _lastNearBoundarySign = 0;
    _wasAtTopBoundary = false;
    _wasAtBottomBoundary = false;
    _scrollStarts = 0;
    _scrollEnds = 0;
    _scrollDragStarts = 0;
    _scrollInertialPhases = 0;
    _scrollTopBoundaryHits = 0;
    _scrollBottomBoundaryHits = 0;
    _scrollOverscrollEvents = 0;
    _scrollOutOfRangeUpdates = 0;
    _scrollMaxOverscrollPx = 0.0;
    _scrollBoundaryReversals = 0;
    _scrollPositionCorrections = 0;
    _scrollMetricsChanges = 0;
    _snapshotsDuringScroll = 0;
    _deferredScrollRebuilds = 0;
    _scrollMinRelPos = null;
    _scrollMaxRelPos = null;
    _scrollLastRelPos = null;
    _scrollGestureDurationsUs.clear();
    _scrollInertialDurationsUs.clear();
  }

  void start({bool autoStop = true}) {
    if (_active) return;
    _active = true;
    _startedAtUtc = DateTime.now().toUtc();
    _stoppedAtUtc = null;
    _frames.clear();
    _themeTraces.clear();
    _snapshots.clear();
    _activeThemeTrace = null;
    _droppedFrames = 0;
    _resetScrollCounters();
    if (!_timingsRegistered) {
      SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
      _timingsRegistered = true;
    }
    _autoStopTimer?.cancel();
    if (autoStop) {
      _autoStopTimer = Timer(maxSessionDuration, stop);
    }
    notifyListeners();
  }

  void stop() {
    if (!_active) return;
    _active = false;
    _stoppedAtUtc = DateTime.now().toUtc();
    _autoStopTimer?.cancel();
    _autoStopTimer = null;
    if (_timingsRegistered) {
      SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
      _timingsRegistered = false;
    }
    notifyListeners();
  }

  void clear() {
    _frames.clear();
    _themeTraces.clear();
    _snapshots.clear();
    _activeThemeTrace = null;
    _droppedFrames = 0;
    _resetScrollCounters();
    notifyListeners();
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!_active) return;
    for (final timing in timings) {
      final sample = _FrameSample(
        buildUs: timing.buildDuration.inMicroseconds,
        rasterUs: timing.rasterDuration.inMicroseconds,
        totalUs: timing.totalSpan.inMicroseconds,
        duringScroll: _scrollActive,
      );
      if (_frames.length >= maxFrames) {
        _frames.removeAt(0);
        _droppedFrames++;
      }
      _frames.add(sample);
    }
  }

  void recordSnapshotDecode({required int bytes, required int decodeUs}) {
    if (!_active) return;
    if (_scrollActive) {
      _snapshotsDuringScroll++;
    }
    if (_snapshots.length >= maxSnapshots) {
      _snapshots.removeAt(0);
    }
    _snapshots.add(_SnapshotSample(
      atUs: _clock.elapsedMicroseconds,
      bytes: bytes,
      decodeUs: decodeUs,
    ));
  }

  void recordDeferredScrollRebuild() {
    if (!_active) return;
    _deferredScrollRebuilds++;
  }

  void _recordDuration(List<int> bucket, int durationUs) {
    if (durationUs < 0) return;
    if (bucket.length >= maxScrollDurations) {
      bucket.removeAt(0);
    }
    bucket.add(durationUs);
  }

  void _updateRelativePosition(ScrollMetrics metrics) {
    final min = metrics.minScrollExtent;
    final max = metrics.maxScrollExtent;
    if (!min.isFinite || !max.isFinite || max <= min) return;
    final rel = ((metrics.pixels - min) / (max - min)).clamp(0.0, 1.0);
    _scrollLastRelPos = rel;
    if (_scrollMinRelPos == null || rel < _scrollMinRelPos!) _scrollMinRelPos = rel;
    if (_scrollMaxRelPos == null || rel > _scrollMaxRelPos!) _scrollMaxRelPos = rel;
  }

  /// Records bounded, non-PII numeric scroll metrics while diagnostics are active.
  void recordScrollNotification(ScrollNotification notification) {
    if (!_active) return;
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return;
    final pixels = metrics.pixels;
    final min = metrics.minScrollExtent;
    final max = metrics.maxScrollExtent;
    _updateRelativePosition(metrics);

    if (notification is ScrollStartNotification) {
      _scrollActive = true;
      _scrollStarts++;
      _scrollGestureStartUs = _clock.elapsedMicroseconds;
      _scrollInertiaStartUs = null;
      _lastScrollPixels = pixels;
      _lastNearBoundarySign = 0;
      _wasAtTopBoundary = pixels <= min + 0.5;
      _wasAtBottomBoundary = pixels >= max - 0.5;
      if (notification.dragDetails != null) {
        _scrollDragStarts++;
        _scrollInDrag = true;
      } else {
        _scrollInDrag = false;
      }
      return;
    }

    if (notification is ScrollUpdateNotification) {
      _scrollActive = true;
      if (_scrollInDrag && notification.dragDetails == null) {
        _scrollInDrag = false;
        _scrollInertiaStartUs = _clock.elapsedMicroseconds;
        _scrollInertialPhases++;
      }
      if (metrics.outOfRange) {
        _scrollOutOfRangeUpdates++;
        final over = pixels < min ? (min - pixels) : (pixels - max);
        if (over > _scrollMaxOverscrollPx) _scrollMaxOverscrollPx = over;
      }
      final atTop = pixels <= min + 0.5;
      final atBottom = pixels >= max - 0.5;
      if (atTop && !_wasAtTopBoundary) _scrollTopBoundaryHits++;
      if (atBottom && !_wasAtBottomBoundary) _scrollBottomBoundaryHits++;
      _wasAtTopBoundary = atTop;
      _wasAtBottomBoundary = atBottom;

      final prev = _lastScrollPixels;
      if (prev != null) {
        final actualDelta = pixels - prev;
        final reportedDelta = notification.scrollDelta;
        if (reportedDelta != null && (actualDelta - reportedDelta).abs() > 1.0) {
          _scrollPositionCorrections++;
        }
        final nearBoundary =
            metrics.outOfRange || pixels <= min + 8.0 || pixels >= max - 8.0;
        if (nearBoundary && actualDelta.abs() > 0.5) {
          final sign = actualDelta > 0 ? 1 : -1;
          if (_lastNearBoundarySign != 0 && _lastNearBoundarySign != sign) {
            _scrollBoundaryReversals++;
          }
          _lastNearBoundarySign = sign;
        } else if (!nearBoundary) {
          _lastNearBoundarySign = 0;
        }
      }
      _lastScrollPixels = pixels;
      return;
    }

    if (notification is OverscrollNotification) {
      _scrollOverscrollEvents++;
      final mag = notification.overscroll.abs();
      if (mag > _scrollMaxOverscrollPx) _scrollMaxOverscrollPx = mag;
      if (notification.overscroll < 0) {
        _scrollTopBoundaryHits++;
      } else {
        _scrollBottomBoundaryHits++;
      }
      return;
    }

    if (notification is ScrollEndNotification) {
      final nowUs = _clock.elapsedMicroseconds;
      _scrollActive = false;
      _scrollInDrag = false;
      _scrollEnds++;
      _lastNearBoundarySign = 0;
      if (_scrollGestureStartUs != null) {
        _recordDuration(_scrollGestureDurationsUs, nowUs - _scrollGestureStartUs!);
        _scrollGestureStartUs = null;
      }
      if (_scrollInertiaStartUs != null) {
        _recordDuration(_scrollInertialDurationsUs, nowUs - _scrollInertiaStartUs!);
        _scrollInertiaStartUs = null;
      }
      notifyListeners();
    }
  }

  /// Records viewport extent/position corrections occurring while scrolling.
  void recordScrollMetricsNotification(ScrollMetricsNotification notification) {
    if (!_active) return;
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return;
    if (!_scrollActive) return;
    _scrollMetricsChanges++;
    final prev = _lastScrollPixels;
    if (prev != null && (metrics.pixels - prev).abs() > 1.0) {
      _scrollPositionCorrections++;
      _lastScrollPixels = metrics.pixels;
    }
  }

  ThemeSwitchTrace? beginThemeSwitch({
    required String fromTheme,
    required String toTheme,
  }) {
    if (!_active) return null;
    final previous = _activeThemeTrace;
    if (previous != null && previous.outcome == 'pending') {
      previous.outcome = 'superseded';
      _logTraceIfEnv(previous);
    }
    final trace = ThemeSwitchTrace(
      id: _nextTraceId++,
      fromTheme: fromTheme,
      toTheme: toTheme,
      startedAtUs: _clock.elapsedMicroseconds,
    );
    _activeThemeTrace = trace;
    if (_themeTraces.length >= maxThemeTraces) {
      _themeTraces.removeAt(0);
    }
    _themeTraces.add(trace);
    return trace;
  }

  void markThemeDartState(ThemeSwitchTrace? trace) {
    if (trace == null || !_active) return;
    trace.dartStateUs = _clock.elapsedMicroseconds - trace.startedAtUs;
    trace.interactiveUs ??= trace.dartStateUs;
  }

  void markThemeFirstFrame(ThemeSwitchTrace? trace) {
    if (trace == null || !_active) return;
    trace.firstFrameUs ??= _clock.elapsedMicroseconds - trace.startedAtUs;
  }

  void markThemeStabilized(ThemeSwitchTrace? trace) {
    if (trace == null || !_active) return;
    trace.stabilizedUs ??= _clock.elapsedMicroseconds - trace.startedAtUs;
    if (trace.outcome != 'pending') {
      _logTraceIfEnv(trace);
    }
    notifyListeners();
  }

  void markThemeIpcSent(ThemeSwitchTrace? trace, {int? commandId}) {
    if (trace == null || !_active) return;
    trace.ipcSentUs ??= _clock.elapsedMicroseconds - trace.startedAtUs;
    if (commandId != null) trace.pendingCommandId = commandId;
  }

  void observePreferenceOutcome({
    required int? commandId,
    required String? state,
    required bool pending,
  }) {
    final trace = _activeThemeTrace;
    if (trace == null || !_active) return;
    if (trace.pendingCommandId == null ||
        commandId == null ||
        commandId != trace.pendingCommandId) {
      return;
    }
    final elapsed = _clock.elapsedMicroseconds - trace.startedAtUs;
    if (state == 'accepted') {
      trace.ipcAcceptedUs ??= elapsed;
      return;
    }
    if (!pending && state != null && trace.outcome == 'pending') {
      trace.ipcSettledUs = elapsed;
      trace.outcome = state;
      _logTraceIfEnv(trace);
      notifyListeners();
    }
  }

  void _logTraceIfEnv(ThemeSwitchTrace trace) {
    if (Platform.environment['MCW_PERF_DIAG'] == '1') {
      stderr.writeln('MCW_PERF event=theme_switch ${jsonEncode(trace.toJson())}');
    }
  }

  static Map<String, Object?> _percentilesMs(List<int> micros) {
    if (micros.isEmpty) {
      return {'count': 0, 'p50_ms': null, 'p95_ms': null, 'max_ms': null};
    }
    final sorted = List<int>.of(micros)..sort();
    double at(double p) {
      final index = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
      return double.parse((sorted[index] / 1000.0).toStringAsFixed(2));
    }
    return {
      'count': sorted.length,
      'p50_ms': at(0.50),
      'p95_ms': at(0.95),
      'max_ms': double.parse((sorted.last / 1000.0).toStringAsFixed(2)),
    };
  }

  static double? _round3(double? value) =>
      value == null ? null : double.parse(value.toStringAsFixed(3));

  Map<String, Object?> toJson() {
    final intervals = <int>[];
    for (var i = 1; i < _snapshots.length; i++) {
      intervals.add(_snapshots[i].atUs - _snapshots[i - 1].atUs);
    }
    final scrollFrames = _frames.where((f) => f.duringScroll).toList(growable: false);
    final buildMode = kReleaseMode
        ? 'release'
        : kProfileMode
            ? 'profile'
            : 'debug';
    return {
      'schema': 'mcw-perf-diag-v1',
      'local_only': true,
      'started_at_utc': _startedAtUtc?.toIso8601String(),
      'stopped_at_utc': (_stoppedAtUtc ?? DateTime.now().toUtc()).toIso8601String(),
      'active': _active,
      'build': {
        'engine_version': _engineVersion,
        'git_commit': kBuildCommit.isEmpty ? 'unspecified' : kBuildCommit,
        'platform': _platform,
        'os_version': Platform.operatingSystemVersion,
        'engine_mode': _engineMode,
        'flutter_build_mode': buildMode,
        'renderer': Platform.isMacOS ? 'skia (FLTEnableImpeller=false)' : 'default',
        'scroll_physics': _scrollPhysics,
      },
      'memory_mib': {
        'current_rss': double.parse((ProcessInfo.currentRss / (1024 * 1024)).toStringAsFixed(1)),
        'max_rss': double.parse((ProcessInfo.maxRss / (1024 * 1024)).toStringAsFixed(1)),
      },
      'frames': {
        'samples': _frames.length,
        'dropped_from_ring': _droppedFrames,
        'over_16_7ms': slowFrame16Count,
        'over_33_3ms': slowFrame33Count,
        'build': _percentilesMs(_frames.map((f) => f.buildUs).toList(growable: false)),
        'raster': _percentilesMs(_frames.map((f) => f.rasterUs).toList(growable: false)),
        'total': _percentilesMs(_frames.map((f) => f.totalUs).toList(growable: false)),
        'during_scroll': {
          'samples': scrollFrames.length,
          'over_16_7ms': slowScrollFrame16Count,
          'over_33_3ms': slowScrollFrame33Count,
          'build': _percentilesMs(scrollFrames.map((f) => f.buildUs).toList(growable: false)),
          'raster': _percentilesMs(scrollFrames.map((f) => f.rasterUs).toList(growable: false)),
          'total': _percentilesMs(scrollFrames.map((f) => f.totalUs).toList(growable: false)),
        },
      },
      'scroll': {
        'starts': _scrollStarts,
        'ends': _scrollEnds,
        'drag_starts': _scrollDragStarts,
        'inertial_phases': _scrollInertialPhases,
        'gesture_duration': _percentilesMs(_scrollGestureDurationsUs),
        'inertial_duration': _percentilesMs(_scrollInertialDurationsUs),
        'viewport_relative_position': {
          'min': _round3(_scrollMinRelPos),
          'max': _round3(_scrollMaxRelPos),
          'last': _round3(_scrollLastRelPos),
        },
        'boundaries': {
          'top_hits': _scrollTopBoundaryHits,
          'bottom_hits': _scrollBottomBoundaryHits,
          'overscroll_events': _scrollOverscrollEvents,
          'out_of_range_updates': _scrollOutOfRangeUpdates,
          'max_overscroll_px': double.parse(_scrollMaxOverscrollPx.toStringAsFixed(2)),
          'direction_reversals': _scrollBoundaryReversals,
        },
        'position_corrections': _scrollPositionCorrections,
        'metrics_changes_during_scroll': _scrollMetricsChanges,
        'snapshots_during_scroll': _snapshotsDuringScroll,
        'deferred_snapshot_rebuilds': _deferredScrollRebuilds,
      },
      'snapshots': {
        'samples': _snapshots.length,
        'decode': _percentilesMs(_snapshots.map((s) => s.decodeUs).toList(growable: false)),
        'interval': _percentilesMs(intervals),
        'max_bytes': _snapshots.isEmpty
            ? 0
            : _snapshots.map((s) => s.bytes).reduce((a, b) => a > b ? a : b),
      },
      'theme_switches': _themeTraces.map((t) => t.toJson()).toList(growable: false),
    };
  }

  String buildCompactReport() {
    final data = toJson();
    final build = data['build'] as Map<String, Object?>;
    final frames = data['frames'] as Map<String, Object?>;
    final total = frames['total'] as Map<String, Object?>;
    final scrollFrames = frames['during_scroll'] as Map<String, Object?>;
    final scroll = data['scroll'] as Map<String, Object?>;
    final boundaries = scroll['boundaries'] as Map<String, Object?>;
    final mem = data['memory_mib'] as Map<String, Object?>;
    final header = [
      'MicCamWatch Performance Diagnostic (local-only, no audio/video/PII)',
      'Version: ${build['engine_version']} · Commit: ${build['git_commit']} · Mode: ${build['flutter_build_mode']} · Renderer: ${build['renderer']} · Scroll: ${build['scroll_physics']}',
      'OS: ${build['platform']} (${build['os_version']})',
      'Memory RSS: ${mem['current_rss']} MiB (max ${mem['max_rss']} MiB)',
      'Frames: ${frames['samples']} sampled, >16.7ms=${frames['over_16_7ms']}, >33.3ms=${frames['over_33_3ms']}, total p50=${total['p50_ms']}ms p95=${total['p95_ms']}ms max=${total['max_ms']}ms',
      'Scroll: starts=${scroll['starts']} ends=${scroll['ends']} scroll_frames=${scrollFrames['samples']} (>16.7ms=${scrollFrames['over_16_7ms']} >33.3ms=${scrollFrames['over_33_3ms']}) max_overscroll_px=${boundaries['max_overscroll_px']} boundary_reversals=${boundaries['direction_reversals']} corrections=${scroll['position_corrections']} snapshots_during_scroll=${scroll['snapshots_during_scroll']}',
      'Theme switches recorded: ${_themeTraces.length}',
      '--- JSON ---',
      const JsonEncoder.withIndent('  ').convert(data),
    ];
    return header.join('\n');
  }

  Future<String> saveLocalReport() async {
    final stamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}miccamwatch-perf');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File('${dir.path}${Platform.pathSeparator}mcw-perf-$stamp.txt');
    await file.writeAsString('${buildCompactReport()}\n');
    return file.path;
  }
}

class PerformanceDiagnosticsPanel extends StatefulWidget {
  const PerformanceDiagnosticsPanel({
    super.key,
    required this.locale,
  });

  final String locale;

  @override
  State<PerformanceDiagnosticsPanel> createState() => _PerformanceDiagnosticsPanelState();
}

class _PerformanceDiagnosticsPanelState extends State<PerformanceDiagnosticsPanel> {
  String? _feedback;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final l = Labels(widget.locale);
    final perf = PerfDiagnostics.instance;
    return ListenableBuilder(
      listenable: perf,
      builder: (context, _) {
        return McwSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l['perfDiagTitle'], style: c.cardTitle),
                        const SizedBox(height: 3),
                        Text(l['perfDiagSubtitle'], style: c.muted),
                      ],
                    ),
                  ),
                  const SizedBox(width: McwSpace.sm),
                  McwStatusBadge(
                    label: l[perf.active ? 'perfDiagActive' : 'perfDiagInactive'],
                    tone: perf.active ? McwStatusTone.info : McwStatusTone.unknown,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: McwSpace.sm),
              Text(l['perfDiagNotice'], style: c.secondary),
              const SizedBox(height: McwSpace.md),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('perf.toggle'),
                    style: mcwPrimaryButtonStyle(context),
                    onPressed: () {
                      setState(() => _feedback = null);
                      if (perf.active) {
                        perf.stop();
                      } else {
                        perf.start();
                      }
                    },
                    icon: Icon(
                      perf.active ? Icons.stop_circle_outlined : Icons.speed_outlined,
                      size: McwSize.iconMd,
                    ),
                    label: Text(l[perf.active ? 'perfDiagStop' : 'perfDiagStart']),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('perf.copy'),
                    style: mcwSecondaryButtonStyle(context),
                    onPressed: perf.hasData
                        ? () async {
                            await Clipboard.setData(
                              ClipboardData(text: perf.buildCompactReport()),
                            );
                            if (mounted) {
                              setState(() => _feedback = l['perfDiagCopied']);
                            }
                          }
                        : null,
                    icon: const Icon(Icons.copy_outlined, size: McwSize.iconMd),
                    label: Text(l['perfDiagCopy']),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('perf.save'),
                    style: mcwSecondaryButtonStyle(context),
                    onPressed: perf.hasData
                        ? () async {
                            try {
                              final path = await perf.saveLocalReport();
                              if (mounted) {
                                setState(() => _feedback = '${l['perfDiagSaved']}: $path');
                              }
                            } on Object catch (e) {
                              if (mounted) {
                                setState(() => _feedback = e.toString());
                              }
                            }
                          }
                        : null,
                    icon: const Icon(Icons.save_alt_outlined, size: McwSize.iconMd),
                    label: Text(l['perfDiagSave']),
                  ),
                ],
              ),
              if (perf.hasData) ...[
                const SizedBox(height: McwSpace.md),
                Text(
                  'Frames: ${perf.frameCount} (>16.7ms: ${perf.slowFrame16Count}, >33.3ms: ${perf.slowFrame33Count}) · Scroll: ${perf.scrollStartCount} (frames: ${perf.scrollFrameCount}, reversals: ${perf.scrollBoundaryReversalCount}, corr: ${perf.scrollPositionCorrectionCount}) · Theme: ${perf.themeTraceCount} · Snapshots: ${perf.snapshotCount}',
                  style: c.numeric.copyWith(fontSize: 12, color: c.textSecondary),
                ),
              ],
              if (_feedback != null) ...[
                const SizedBox(height: McwSpace.sm),
                SelectableText(_feedback!, style: c.muted),
              ],
            ],
          ),
        );
      },
    );
  }
}
