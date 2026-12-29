import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miccamwatch_desktop/consultation.dart';
import 'package:miccamwatch_desktop/consultation_model.dart';
import 'package:miccamwatch_desktop/consultation_panels.dart';
import 'package:miccamwatch_desktop/main.dart';
import 'package:miccamwatch_desktop/perf_diagnostics.dart';
import 'package:miccamwatch_desktop/snapshot.dart' as wire;
import 'package:miccamwatch_desktop/theme/mcw_theme.dart';

const _session = '0123456789abcdef0123456789abcdef';

List<Map<String, dynamic>> _pageEvents(int page, int perPage) {
  final base = DateTime.utc(2026, 12, 26, 12, 0, 0);
  return [
    for (var i = 0; i < perPage; i++)
      () {
        final idx = page * perPage + i;
        return {
          'observed_at': base.subtract(Duration(minutes: idx)).toIso8601String(),
          'resource': idx.isEven ? 'microphone' : 'camera',
          'activity': idx % 5 == 0 ? 'ready' : 'active',
          'action': idx % 3 == 0 ? 'stop' : 'start',
          'confidence': 'high',
          'application': idx % 4 == 0 ? 'Unattributed camera stream' : 'TestApp_${idx % 12}.app',
          'pid': idx % 4 == 0 ? null : 2000 + idx,
        };
      }(),
  ];
}

Future<ConsultationClient> _loadedClient(int pages, int perPage) async {
  var seq = 1;
  final client = ConsultationClient(send: (_) async {});
  client.update(
    ConsultationView.fromJson({'available': true, 'reason': null, 'result': null}),
    _session,
    seq++,
    true,
    operational: true,
  );
  for (var p = 0; p < pages; p++) {
    if (p == 0) {
      unawaited(client.refreshHistory());
    } else {
      unawaited(client.loadMore());
    }
    final nextCursor = p + 1 < pages ? 'cursor-${p + 1}' : null;
    client.update(
      ConsultationView.fromJson({
        'available': true,
        'reason': null,
        'result': {
          'id': p + 1,
          'state': 'succeeded',
          'code': null,
          'detail': null,
          'operation': 'history',
          'history': {
            'ordering': 'recorded_newest_first',
            'events': _pageEvents(p, perPage),
            'next_cursor': nextCursor,
            'incomplete': false,
            'issues': <String>[],
          },
          'diagnostics': null,
          'autostart': null,
          'tools': null,
        },
      }),
      _session,
      seq++,
      true,
      operational: true,
    );
  }
  return client;
}

void main() {
  testWidgets('virtualized HistoryPanel renders only visible rows and scrolls fast (210 entries)', (tester) async {
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final light = buildMcwTheme(false);
    final dark = buildMcwTheme(true);
    final client = await _loadedClient(7, 30); // 210 real validated entries
    addTearDown(client.dispose);
    expect(client.entries.length, 210);

    Future<Map<String, Object>> measure({required bool useViewport}) async {
      final isDark = ValueNotifier<bool>(false);
      Widget buildHost() => ValueListenableBuilder<bool>(
        valueListenable: isDark,
        builder: (_, d, _) => MaterialApp(
          theme: d ? dark : light,
          themeAnimationDuration: Duration.zero,
          home: Scaffold(
            body: useViewport
                ? HistoryPanel(
                    client: client,
                    locale: 'ru',
                    advanced: true,
                    useViewport: true,
                    viewportPadding: const EdgeInsets.all(24),
                    maxContentWidth: 1140,
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: HistoryPanel(
                      client: client,
                      locale: 'ru',
                      advanced: true,
                      useViewport: false,
                    ),
                  ),
          ),
        ),
      );

      final mountSw = Stopwatch()..start();
      await tester.pumpWidget(buildHost());
      await tester.pump();
      mountSw.stop();

      final builtRows = find
          .byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('history.entry.'))
          .evaluate()
          .length;

      final scrollUs = <int>[];
      final scrollable = find.byType(Scrollable).first;
      for (var i = 0; i < 20; i++) {
        final sw = Stopwatch()..start();
        await tester.drag(scrollable, const Offset(0, -220));
        await tester.pump();
        sw.stop();
        scrollUs.add(sw.elapsedMicroseconds);
      }
      scrollUs.sort();

      final themeUs = <int>[];
      for (var i = 0; i < 4; i++) {
        final sw = Stopwatch()..start();
        isDark.value = !isDark.value;
        await tester.pump();
        sw.stop();
        themeUs.add(sw.elapsedMicroseconds);
      }
      isDark.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      return {
        'mount_ms': (mountSw.elapsedMicroseconds / 1000.0).toStringAsFixed(2),
        'built_rows': builtRows,
        'scroll_avg_ms': (scrollUs.reduce((a, b) => a + b) / scrollUs.length / 1000.0).toStringAsFixed(2),
        'scroll_p95_ms': (scrollUs[(scrollUs.length * 0.95).floor()] / 1000.0).toStringAsFixed(2),
        'theme_avg_ms': (themeUs.reduce((a, b) => a + b) / themeUs.length / 1000.0).toStringAsFixed(2),
      };
    }

    final legacy = await measure(useViewport: false);
    final virtualized = await measure(useViewport: true);

    // Measure SnapshotInput chunk parsing (new slice-based)
    final samplePayload = utf8.encode(jsonEncode({
      'type': 'snapshot',
      'protocol_version': wire.protocolVersion,
      'sequence': 1,
      'observed_at': DateTime.now().toUtc().toIso8601String(),
      'engine': {'version': '0.24.0', 'platform': 'macos', 'mode': 'operational', 'state': 'healthy', 'detail': null},
      'locale': 'ru',
      'cadence': {'native_ms': 750, 'camera_inventory_ms': 3000, 'requested_ms': null, 'presentation_ms': 750},
      'observation_session': {
        'phase': 'idle', 'session_id': null, 'started_at': null, 'path': null,
        'events_written': 0, 'bytes_written': 0, 'last_error': null,
        'max_bytes': 33554432, 'origin': 'native_owner',
        'cadence': {'native_ms': 750, 'camera_inventory_ms': 3000, 'requested_ms': null, 'presentation_ms': 750},
      },
      'resources': [
        {'resource': 'microphone', 'activity': 'active', 'coverage': 'complete', 'confidence': 'high', 'active_count': 1, 'ready_count': 0},
        {'resource': 'camera', 'activity': 'none_observed', 'coverage': 'complete', 'confidence': 'high', 'active_count': 0, 'ready_count': 0},
      ],
      'accesses': [
        for (var i = 0; i < 16; i++)
          {'resource': 'microphone', 'activity': 'active', 'confidence': 'high', 'risk': 'expected', 'application': 'App_$i', 'pid': 1000 + i, 'device': 'Mic', 'started_at': DateTime.now().toUtc().toIso8601String()},
      ],
      'collectors': [{'collector': 'coreaudio_input', 'state': 'healthy', 'detail': null}],
      'observation_gaps': <String>[],
      'protection': {
        'microphone': {'state': 'unmuted', 'requested': false, 'service_active': false, 'detail': null},
        'camera': {'state': 'allowed', 'requested': false, 'service_active': false, 'detail': null},
      },
      'diagnostics': <String>[],
      'truncated': false,
      'controls': {'session': _session, 'microphone': {'can_enable': false, 'can_release': false, 'current_requested': false, 'generation': 1, 'reason': null}, 'command': null},
      'preferences': {'available': false, 'writable': false, 'profile_writable': false, 'values': null, 'applied_profile': null, 'effects': {'capture_notifications_supported': false, 'capture_sounds_supported': false, 'history_recording_supported': false, 'history_recording_active': false}, 'reason': null, 'command': null},
    }));
    final sampleLine = [...samplePayload, 10];
    final parseMs = await tester.runAsync(() async {
      final sw = Stopwatch()..start();
      for (var i = 0; i < 100; i++) {
        final s = wire.SnapshotSession();
        final done = Completer<void>();
        final inp = wire.SnapshotInput(Stream<List<int>>.fromIterable([sampleLine]), s, onSnapshot: () {}, onDone: () {
          if (!done.isCompleted) done.complete();
        });
        await done.future;
        await inp.close();
        s.dispose();
      }
      sw.stop();
      return sw.elapsedMicroseconds / 1000.0;
    }) ?? 0.0;

    // ignore: avoid_print
    print('HISTORY_LEGACY_200=$legacy');
    // ignore: avoid_print
    print('HISTORY_VIRTUALIZED_200=$virtualized');
    // ignore: avoid_print
    print('SNAPSHOT_PARSE_100_MS=${parseMs.toStringAsFixed(2)}');

    expect(legacy['built_rows'] as int, 210);
    expect(virtualized['built_rows'] as int, lessThan(40));
  });

  testWidgets('rapid theme switches stay non-blocking, flush queued write, and roll back on failure', (tester) async {
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final stream = StreamController<List<int>>();
    final sent = <Map<String, dynamic>>[];
    addTearDown(() async {
      PerfDiagnostics.instance.stop();
      PerfDiagnostics.instance.clear();
      await stream.close();
    });

    void sendSnap(
      int seq, {
      String theme = 'light',
      String lastPage = 'settings',
      Map<String, dynamic>? prefCommand,
    }) {
      final payload = {
        'type': 'snapshot',
        'protocol_version': wire.protocolVersion,
        'sequence': seq,
        'observed_at': DateTime.now().toUtc().toIso8601String(),
        'engine': {
          'version': '0.25.0-rc-macos.2',
          'platform': 'macos',
          'mode': 'operational',
          'state': 'healthy',
          'detail': null,
        },
        'locale': 'en',
        'cadence': {
          'native_ms': 2000,
          'camera_inventory_ms': 30000,
          'requested_ms': null,
          'presentation_ms': 2000,
        },
        'observation_session': {
          'phase': 'idle',
          'session_id': null,
          'started_at': null,
          'path': null,
          'events_written': 0,
          'bytes_written': 0,
          'last_error': null,
          'max_bytes': 33554432,
          'origin': 'native_owner',
          'cadence': {
            'native_ms': 2000,
            'camera_inventory_ms': 30000,
            'requested_ms': null,
            'presentation_ms': 2000,
          },
        },
        'resources': [
          {
            'resource': 'microphone',
            'activity': 'none_observed',
            'coverage': 'complete',
            'confidence': 'high',
            'active_count': 0,
            'ready_count': 0,
          },
          {
            'resource': 'camera',
            'activity': 'unknown',
            'coverage': 'incomplete',
            'confidence': 'low',
            'active_count': 0,
            'ready_count': 0,
          },
        ],
        'accesses': <Map<String, dynamic>>[],
        'collectors': [
          {'collector': 'coreaudio_input', 'state': 'healthy', 'detail': null},
        ],
        'observation_gaps': <String>[],
        'protection': {
          'microphone': {'state': 'unmuted', 'requested': false, 'service_active': false, 'detail': null},
          'camera': {'state': 'unknown', 'requested': false, 'service_active': false, 'detail': null},
        },
        'diagnostics': <String>[],
        'truncated': false,
        'controls': {
          'session': _session,
          'microphone': {
            'can_enable': false,
            'can_release': false,
            'current_requested': false,
            'generation': 1,
            'reason': null,
          },
          'command': null,
        },
        'preferences': {
          'available': true,
          'writable': true,
          'profile_writable': true,
          'values': {
            'notifications_enabled': true,
            'sound_enabled': false,
            'history_enabled': true,
            'profile': 'balanced',
            'pause_notifications_until': null,
            'notifications_paused': false,
            'desktop_appearance': {
              'theme': theme,
              'advanced': false,
              'last_page': lastPage,
              'onboarding_seen': true,
            },
            'automatic_updates': true,
            'last_automatic_check': null,
            'monochrome_icons': true,
          },
          'applied_profile': 'balanced',
          'effects': {
            'capture_notifications_supported': true,
            'capture_sounds_supported': true,
            'history_recording_supported': true,
            'history_recording_active': true,
          },
          'reason': null,
          'command': prefCommand,
        },
        'consultation': {'available': true, 'reason': null, 'result': null},
      };
      stream.add([...utf8.encode(jsonEncode(payload)), 10]);
    }

    await tester.pumpWidget(MicCamWatchApp(
      inputStream: stream.stream,
      sendCommandOverride: (msg) async => sent.add(msg),
      onTransportDone: () {},
    ));
    sendSnap(1, theme: 'light', lastPage: 'settings');
    await tester.pump();
    await tester.pump();

    // Perf diagnostics must be disabled by default.
    expect(PerfDiagnostics.instance.active, isFalse);
    PerfDiagnostics.instance.start(autoStop: false);

    // 1. Click Dark theme chip -> immediate optimistic UI switch + command #1 sent.
    final darkChip = find.widgetWithText(ChoiceChip, 'Dark');
    final lightChip = find.widgetWithText(ChoiceChip, 'Light');
    expect(darkChip, findsOneWidget);
    await tester.tap(darkChip);
    await tester.pump();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).theme?.brightness, Brightness.dark);

    final prefCmds = () => sent.where((m) => m['type'] == 'preferences_command').toList();
    expect(prefCmds().length, 1);
    final cmd1 = prefCmds().last['request'] as Map<String, dynamic>;
    expect((cmd1['value'] as Map<String, dynamic>)['theme'], 'dark');

    // 2. While command #1 is still in flight (not yet settled!), Light chip must
    //    REMAIN enabled and tapping it must immediately switch back to Light!
    expect(tester.widget<ChoiceChip>(lightChip).onSelected, isNotNull);
    await tester.tap(lightChip);
    await tester.pump();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).theme?.brightness, Brightness.light);
    // Queued, not double-sent concurrently while command #1 is in flight.
    expect(prefCmds().length, 1);

    // 3. Rust completes command #1 -> queued Light command #2 flushes automatically.
    sendSnap(
      2,
      theme: 'dark',
      prefCommand: {
        'id': cmd1['id'],
        'key': 'desktop_appearance',
        'value': cmd1['value'],
        'state': 'succeeded',
        'code': null,
        'detail': null,
      },
    );
    await tester.pump();
    await tester.pump();
    expect(prefCmds().length, 2);
    final cmd2 = prefCmds().last['request'] as Map<String, dynamic>;
    expect((cmd2['value'] as Map<String, dynamic>)['theme'], 'light');
    // Visual state stayed Light (never flickered back to Dark!).
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).theme?.brightness, Brightness.light);

    // 4. Now simulate persistence FAILURE on command #2 (authoritative remains 'dark')
    //    -> visual theme must cleanly reconcile back to 'dark'.
    sendSnap(
      3,
      theme: 'dark',
      prefCommand: {
        'id': cmd2['id'],
        'key': 'desktop_appearance',
        'value': cmd2['value'],
        'state': 'failed',
        'code': 'preferences_error',
        'detail': 'Simulated disk error',
      },
    );
    await tester.pump();
    await tester.pump();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).theme?.brightness, Brightness.dark);

    // Verify opt-in perf report contains theme traces and zero PII.
    final report = PerfDiagnostics.instance.buildCompactReport();
    expect(report, contains('mcw-perf-diag-v1'));
    expect(report, contains('0.25.0-rc-macos.2'));
    expect(PerfDiagnostics.instance.themeTraceCount, 2);
  });

  testWidgets(
    'macOS scroll physics comparison: default Bouncing vs Clamping vs McwScrollBehavior',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
    tester.view.physicalSize = const Size(1180, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final light = buildMcwTheme(false);

    Future<Map<String, Object>> evaluatePhysics({
      required String name,
      required ScrollBehavior behavior,
    }) async {
      final controller = ScrollController();
      final layoutTick = ValueNotifier<int>(0);
      addTearDown(controller.dispose);
      addTearDown(layoutTick.dispose);

      var maxOverscroll = 0.0;
      var outOfRangeFrames = 0;
      var boundaryReversals = 0;
      var positionCorrections = 0;
      double? prevPixels;
      int lastNearEdgeSign = 0;

      void samplePosition({bool fromLayout = false}) {
        if (!controller.hasClients) return;
        final pos = controller.position;
        final min = pos.minScrollExtent;
        final max = pos.maxScrollExtent;
        final px = pos.pixels;
        if (pos.outOfRange) {
          outOfRangeFrames++;
          final over = px < min ? (min - px) : (px - max);
          maxOverscroll = math.max(maxOverscroll, over);
        }
        if (prevPixels != null) {
          final delta = px - prevPixels!;
          if (fromLayout && delta.abs() > 0.5) {
            positionCorrections++;
          }
          final nearEdge = pos.outOfRange || px <= min + 12.0 || px >= max - 12.0;
          if (nearEdge && delta.abs() > 0.5) {
            final sign = delta > 0 ? 1 : -1;
            if (lastNearEdgeSign != 0 && lastNearEdgeSign != sign) {
              boundaryReversals++;
            }
            lastNearEdgeSign = sign;
          } else if (!nearEdge) {
            lastNearEdgeSign = 0;
          }
        }
        prevPixels = px;
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: light,
          scrollBehavior: behavior,
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: layoutTick,
              builder: (_, tick, _) => SingleChildScrollView(
                controller: controller,
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Changing child height by 0.5px forces _RenderSingleChildViewport.performLayout
                    // just like a live status/clock/hover layout pass on Overview or Settings.
                    SizedBox(height: 12.0 + (tick.isEven ? 0.0 : 0.5)),
                    for (var i = 0; i < 28; i++)
                      Container(
                        height: 64,
                        margin: const EdgeInsets.only(bottom: 10),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text('Row $i (tick $tick)'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(controller.position.maxScrollExtent, greaterThan(900));

      // 1. Measure in-bounds inertial settling for a realistic 2500 px/s trackpad fling.
      final midPos = controller.position;
      final sim2500 = midPos.physics.createBallisticSimulation(
        midPos.copyWith(pixels: 100.0),
        2500.0,
      );
      var simDurationMs = 0;
      var simDistancePx = 0.0;
      if (sim2500 != null) {
        for (var ms = 16; ms <= 4000; ms += 16) {
          final t = ms / 1000.0;
          if (sim2500.isDone(t)) {
            simDurationMs = ms;
            simDistancePx = (sim2500.x(t) - 100.0).abs();
            break;
          }
        }
      }

      // 2. Scroll down to bottom edge, then fling past bottom AND trigger mid-boundary layout ticks
      //    (reproduces macOS _RenderSingleChildViewport.performLayout() hard-clamp fight).
      controller.jumpTo(controller.position.maxScrollExtent - 140);
      await tester.pump();
      prevPixels = controller.position.pixels;
      lastNearEdgeSign = 0;

      final scrollable = find.byType(Scrollable).first;
      await tester.fling(scrollable, const Offset(0, -320), 4200);
      for (var frame = 0; frame < 35; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        samplePosition();
        if (frame == 2 || frame == 5 || frame == 8) {
          layoutTick.value++;
          await tester.pump();
          samplePosition(fromLayout: true);
        }
      }

      // 3. Scroll back near top edge, then fling hard upward into top boundary
      //    (also exercises Flutter 3.47.8 BouncingScrollSimulation's unclamped negative velocity).
      controller.jumpTo(140);
      await tester.pump();
      prevPixels = controller.position.pixels;
      lastNearEdgeSign = 0;

      await tester.fling(scrollable, const Offset(0, 320), 6500);
      for (var frame = 0; frame < 35; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        samplePosition();
        if (frame == 2 || frame == 5 || frame == 8) {
          layoutTick.value++;
          await tester.pump();
          samplePosition(fromLayout: true);
        }
      }

      // 4. Measure involuntary boundary reversals from flings + layout ticks BEFORE
      //    intentional rapid direction reversals.
      final involuntaryBoundaryReversals = boundaryReversals;

      // 5. Intentional rapid direction reversals right at the top boundary.
      final gesture = await tester.startGesture(
        tester.getCenter(scrollable),
        kind: PointerDeviceKind.trackpad,
      );
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, 40));
        await tester.pump(const Duration(milliseconds: 16));
        samplePosition();
        await gesture.moveBy(const Offset(0, -10));
        await tester.pump(const Duration(milliseconds: 16));
        samplePosition();
      }
      await gesture.up();
      for (var frame = 0; frame < 15; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        samplePosition();
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      return {
        'config': name,
        'max_overscroll_px': double.parse(maxOverscroll.toStringAsFixed(2)),
        'out_of_range_frames': outOfRangeFrames,
        'involuntary_boundary_reversals': involuntaryBoundaryReversals,
        'total_boundary_reversals': boundaryReversals,
        'layout_position_corrections': positionCorrections,
        'fling_2500_settle_ms': simDurationMs,
        'fling_2500_distance_px': double.parse(simDistancePx.toStringAsFixed(1)),
      };
    }

    final baseline = await evaluatePhysics(
      name: 'default_macos_bouncing_fast',
      behavior: const MaterialScrollBehavior(),
    );
    final pureClamping = await evaluatePhysics(
      name: 'pure_clamping',
      behavior: const _FixedPhysicsScrollBehavior(
        ClampingScrollPhysics(parent: RangeMaintainingScrollPhysics()),
      ),
    );
    final mcwDesktop = await evaluatePhysics(
      name: 'mcw_macos_desktop_clamping',
      behavior: const McwScrollBehavior(),
    );

    // ignore: avoid_print
    print('MACOS_SCROLL_BASELINE=$baseline');
    // ignore: avoid_print
    print('MACOS_SCROLL_PURE_CLAMPING=$pureClamping');
    // ignore: avoid_print
    print('MACOS_SCROLL_MCW_DESKTOP=$mcwDesktop');

    // Baseline demonstrably overscrolls and exhibits boundary snap-back / reversals.
    expect(baseline['max_overscroll_px'] as double, greaterThan(10.0));
    expect(baseline['out_of_range_frames'] as int, greaterThan(0));
    expect(baseline['involuntary_boundary_reversals'] as int, greaterThan(0));
    expect(baseline['layout_position_corrections'] as int, greaterThan(0));

    // Selected McwScrollBehavior completely eliminates boundary overscroll, involuntary
    // boundary reversals, and layout snap-back corrections while preserving macOS crisp
    // desktop deceleration (< pure Android clamping settle time).
    expect(mcwDesktop['max_overscroll_px'] as double, 0.0);
    expect(mcwDesktop['out_of_range_frames'] as int, 0);
    expect(mcwDesktop['involuntary_boundary_reversals'] as int, 0);
    expect(mcwDesktop['layout_position_corrections'] as int, 0);
    expect(
      mcwDesktop['fling_2500_settle_ms'] as int,
      lessThan(pureClamping['fling_2500_settle_ms'] as int),
    );
  });

  testWidgets('McwScrollBehavior customizes macOS only and preserves Windows/Linux defaults + short lists + keyboard', (tester) async {
    Future<ScrollPhysics> resolvedPhysics(TargetPlatform platform) async {
      late ScrollPhysics resolved;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildMcwTheme(false).copyWith(platform: platform),
          themeAnimationDuration: Duration.zero,
          scrollBehavior: const McwScrollBehavior(),
          home: Builder(
            builder: (context) {
              resolved = ScrollConfiguration.of(context).getScrollPhysics(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return resolved;
    }

    final macPhysics = await resolvedPhysics(TargetPlatform.macOS);
    final winPhysics = await resolvedPhysics(TargetPlatform.windows);
    final linuxPhysics = await resolvedPhysics(TargetPlatform.linux);

    expect(macPhysics, isA<McwMacOsScrollPhysics>());
    expect(macPhysics, isA<ClampingScrollPhysics>());
    expect(macPhysics.parent, isA<RangeMaintainingScrollPhysics>());
    expect(macPhysics.dragStartDistanceMotionThreshold, isNull);
    expect(macPhysics.carriedMomentum(3000.0), 0.0);

    // Windows and Linux stay strictly on Flutter's default ClampingScrollPhysics.
    expect(winPhysics, isA<ClampingScrollPhysics>());
    expect(winPhysics, isNot(isA<McwMacOsScrollPhysics>()));
    expect(linuxPhysics, isA<ClampingScrollPhysics>());
    expect(linuxPhysics, isNot(isA<McwMacOsScrollPhysics>()));

    // Short list / empty history on macOS never overscrolls or jitters.
    final macTheme = buildMcwTheme(false).copyWith(platform: TargetPlatform.macOS);
    final shortCtrl = ScrollController();
    addTearDown(shortCtrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: macTheme,
        themeAnimationDuration: Duration.zero,
        scrollBehavior: const McwScrollBehavior(),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: shortCtrl,
            child: const SizedBox(height: 120, child: Text('Short page')),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(Scrollable), const Offset(0, -200));
    await tester.pump();
    expect(shortCtrl.position.pixels, 0.0);
    expect(shortCtrl.position.outOfRange, isFalse);

    // Keyboard PageDown / PageUp scrolling stays intact on macOS.
    final longCtrl = ScrollController();
    addTearDown(longCtrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: macTheme,
        themeAnimationDuration: Duration.zero,
        scrollBehavior: const McwScrollBehavior(),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: longCtrl,
            child: Focus(
              autofocus: true,
              child: Column(
                children: [for (var i = 0; i < 40; i++) SizedBox(height: 50, child: Text('Item $i'))],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pumpAndSettle();
    expect(longCtrl.position.pixels, greaterThan(0.0));
    expect(longCtrl.position.outOfRange, isFalse);
  });

  testWidgets(
    'MicCamWatchApp on macOS: zero boundary overscroll, opt-in scroll diagnostics, and live snapshot deferral',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
    tester.view.physicalSize = const Size(1040, 620);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final stream = StreamController<List<int>>();
    final sent = <Map<String, dynamic>>[];
    addTearDown(() async {
      PerfDiagnostics.instance.stop();
      PerfDiagnostics.instance.clear();
      await stream.close();
    });

    void sendSnap(int seq, {String lastPage = 'settings', String theme = 'light', int activeCount = 0}) {
      final payload = {
        'type': 'snapshot',
        'protocol_version': wire.protocolVersion,
        'sequence': seq,
        'observed_at': DateTime.now().toUtc().toIso8601String(),
        'engine': {
          'version': '0.25.0-rc-macos.2',
          'platform': 'macos',
          'mode': 'operational',
          'state': 'healthy',
          'detail': null,
        },
        'locale': 'en',
        'cadence': {
          'native_ms': 2000,
          'camera_inventory_ms': 30000,
          'requested_ms': null,
          'presentation_ms': 2000,
        },
        'observation_session': {
          'phase': 'idle',
          'session_id': null,
          'started_at': null,
          'path': null,
          'events_written': 0,
          'bytes_written': 0,
          'last_error': null,
          'max_bytes': 33554432,
          'origin': 'native_owner',
          'cadence': {
            'native_ms': 2000,
            'camera_inventory_ms': 30000,
            'requested_ms': null,
            'presentation_ms': 2000,
          },
        },
        'resources': [
          {
            'resource': 'microphone',
            'activity': activeCount > 0 ? 'active' : 'none_observed',
            'coverage': 'complete',
            'confidence': 'high',
            'active_count': activeCount,
            'ready_count': 0,
          },
          {
            'resource': 'camera',
            'activity': 'none_observed',
            'coverage': 'complete',
            'confidence': 'high',
            'active_count': 0,
            'ready_count': 0,
          },
        ],
        'accesses': [
          for (var i = 0; i < activeCount; i++)
            {
              'resource': 'microphone',
              'activity': 'active',
              'confidence': 'high',
              'risk': 'expected',
              'application': 'App_$i',
              'pid': 1000 + i,
              'device': 'Mic',
              'started_at': DateTime.now().toUtc().toIso8601String(),
            },
        ],
        'collectors': [{'collector': 'coreaudio_input', 'state': 'healthy', 'detail': null}],
        'observation_gaps': <String>[],
        'protection': {
          'microphone': {'state': 'unmuted', 'requested': false, 'service_active': false, 'detail': null},
          'camera': {'state': 'allowed', 'requested': false, 'service_active': false, 'detail': null},
        },
        'diagnostics': <String>[],
        'truncated': false,
        'controls': {
          'session': _session,
          'microphone': {
            'can_enable': false,
            'can_release': false,
            'current_requested': false,
            'generation': 1,
            'reason': null,
          },
          'command': null,
        },
        'preferences': {
          'available': true,
          'writable': true,
          'profile_writable': true,
          'values': {
            'notifications_enabled': true,
            'sound_enabled': false,
            'history_enabled': true,
            'profile': 'balanced',
            'pause_notifications_until': null,
            'notifications_paused': false,
            'desktop_appearance': {
              'theme': theme,
              'advanced': true,
              'last_page': lastPage,
              'onboarding_seen': true,
            },
            'automatic_updates': true,
            'last_automatic_check': null,
            'monochrome_icons': true,
          },
          'applied_profile': 'balanced',
          'effects': {
            'capture_notifications_supported': true,
            'capture_sounds_supported': true,
            'history_recording_supported': true,
            'history_recording_active': true,
          },
          'reason': null,
          'command': null,
        },
        'consultation': {'available': true, 'reason': null, 'result': null},
      };
      stream.add([...utf8.encode(jsonEncode(payload)), 10]);
    }

    await tester.pumpWidget(MicCamWatchApp(
      inputStream: stream.stream,
      sendCommandOverride: (msg) async => sent.add(msg),
      onTransportDone: () {},
    ));
    sendSnap(1, lastPage: 'settings');
    await tester.pump();
    await tester.pump();

    // Diagnostics remain disabled by default and record zero scroll data when off.
    expect(PerfDiagnostics.instance.active, isFalse);
    final settingsScroll = find.byKey(const ValueKey(AppPage.settings));
    expect(settingsScroll, findsOneWidget);
    await tester.fling(settingsScroll, const Offset(0, -400), 3000);
    await tester.pumpAndSettle();
    expect(PerfDiagnostics.instance.hasData, isFalse);
    expect(PerfDiagnostics.instance.scrollStartCount, 0);

    // Enable opt-in diagnostics, fling to bottom and back to top while snapshots arrive mid-scroll.
    PerfDiagnostics.instance.start(autoStop: false);
    await tester.fling(settingsScroll, const Offset(0, -500), 4500);
    for (var i = 0; i < 20; i++) {
      if (i == 3) sendSnap(2, lastPage: 'settings');
      await tester.pump(const Duration(milliseconds: 16));
      final scrollableState = tester.state<ScrollableState>(
        find.descendant(of: settingsScroll, matching: find.byType(Scrollable)).first,
      );
      expect(scrollableState.position.outOfRange, isFalse);
    }
    await tester.pumpAndSettle();

    await tester.fling(settingsScroll, const Offset(0, 600), 5000);
    for (var i = 0; i < 25; i++) {
      if (i == 3) sendSnap(3, lastPage: 'settings');
      await tester.pump(const Duration(milliseconds: 16));
      final scrollableState = tester.state<ScrollableState>(
        find.descendant(of: settingsScroll, matching: find.byType(Scrollable)).first,
      );
      expect(scrollableState.position.outOfRange, isFalse);
    }
    await tester.pumpAndSettle();

    // Verify scroll diagnostics recorded cleanly with zero boundary jitter or PII.
    final diagJson = PerfDiagnostics.instance.toJson();
    final scrollData = diagJson['scroll'] as Map<String, Object?>;
    final boundaries = scrollData['boundaries'] as Map<String, Object?>;
    expect(scrollData['starts'] as int, greaterThanOrEqualTo(2));
    expect(scrollData['ends'] as int, greaterThanOrEqualTo(2));
    expect(boundaries['out_of_range_updates'] as int, 0);
    expect(boundaries['direction_reversals'] as int, 0);
    expect(scrollData['position_corrections'] as int, 0);
    final reportText = PerfDiagnostics.instance.buildCompactReport();
    expect(reportText, contains('Scroll:'));
    expect(reportText, contains('0.25.0-rc-macos.2'));
    expect(reportText, isNot(contains('App_0')));

    // Switch to Overview (live page) and verify mid-scroll snapshot deferral flushes cleanly at ScrollEnd.
    await tester.tap(find.byKey(const ValueKey('navigation.overview')));
    await tester.pumpAndSettle();
    final overviewScroll = find.byKey(const ValueKey(AppPage.overview));
    expect(overviewScroll, findsOneWidget);

    // Start a drag on Overview, inject a live snapshot mid-drag, verify it updates cleanly after release!
    final drag = await tester.startGesture(
      tester.getCenter(overviewScroll),
      kind: PointerDeviceKind.trackpad,
    );
    await drag.moveBy(const Offset(0, -80));
    await tester.pump();
    sendSnap(4, lastPage: 'overview', activeCount: 1);
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('App_0'), findsAtLeastNWidgets(1));

    // Also verify 210-entry HistoryPanel under McwScrollBehavior on macOS has zero boundary overscroll.
    final historyClient = await _loadedClient(7, 30);
    addTearDown(historyClient.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildMcwTheme(false),
        themeAnimationDuration: Duration.zero,
        scrollBehavior: const McwScrollBehavior(),
        home: Scaffold(
          body: HistoryPanel(
            client: historyClient,
            locale: 'ru',
            advanced: true,
            useViewport: true,
            viewportPadding: const EdgeInsets.all(24),
            maxContentWidth: 1140,
          ),
        ),
      ),
    );
    await tester.pump();
    final historyScroll = find.byKey(const ValueKey('history.viewport'));
    expect(historyScroll, findsOneWidget);
    await tester.fling(historyScroll, const Offset(0, -800), 6000);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final state = tester.state<ScrollableState>(
        find.descendant(of: historyScroll, matching: find.byType(Scrollable)).first,
      );
      expect(state.position.outOfRange, isFalse);
    }
    await tester.fling(historyScroll, const Offset(0, 900), 7000);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final state = tester.state<ScrollableState>(
        find.descendant(of: historyScroll, matching: find.byType(Scrollable)).first,
      );
      expect(state.position.outOfRange, isFalse);
    }
    await tester.pumpAndSettle();
  });
}

class _FixedPhysicsScrollBehavior extends MaterialScrollBehavior {
  const _FixedPhysicsScrollBehavior(this.physics);
  final ScrollPhysics physics;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => physics;
}
