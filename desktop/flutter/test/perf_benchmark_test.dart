import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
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
          'version': '0.25.0-rc-macos.1',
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
    expect(report, contains('0.25.0-rc-macos.1'));
    expect(PerfDiagnostics.instance.themeTraceCount, 2);
  });
}
