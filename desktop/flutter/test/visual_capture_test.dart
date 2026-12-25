import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miccamwatch_desktop/main.dart';

const _session = '0123456789abcdef0123456789abcdef';

Future<void> _loadRealFonts() async {
  Future<void> loadFont(String family, List<String> paths) async {
    final loader = FontLoader(family);
    var loaded = 0;
    for (final path in paths) {
      final file = File(path);
      if (file.existsSync()) {
        final bytes = file.readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
        loaded++;
      }
    }
    if (loaded > 0) await loader.load();
  }

  await loadFont('Segoe UI Variable Text', [r'C:\Windows\Fonts\SegUIVar.ttf']);
  await loadFont('Segoe UI Variable Display', [r'C:\Windows\Fonts\SegUIVar.ttf']);
  await loadFont('Segoe UI', [
    r'C:\Windows\Fonts\segoeui.ttf',
    r'C:\Windows\Fonts\segoeuib.ttf',
    r'C:\Windows\Fonts\seguisb.ttf',
    r'C:\Windows\Fonts\segoeuisl.ttf',
  ]);
  await loadFont('Microsoft YaHei UI', [r'C:\Windows\Fonts\msyh.ttc']);
  await loadFont('Yu Gothic UI', [r'C:\Windows\Fonts\YuGothR.ttc']);
  await loadFont('MaterialIcons', [
    r'C:\Users\stcui\AppData\Local\MicCamWatchQualification\ui-native-flutter-20261027\tools\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf',
  ]);
}

Map<String, dynamic> _snapshot({
  required int seq,
  required bool dark,
  required bool advanced,
  required String page,
  String locale = 'fr',
  String scenario = 'active',
  Map<String, dynamic>? consultationResult,
}) {
  final now = DateTime.now().toUtc().toIso8601String();
  final active = scenario == 'active';
  final idle = scenario == 'idle';
  final degraded = scenario == 'degraded';
  final accesses = <Map<String, dynamic>>[];
  if (active) {
    accesses.addAll([
      {
        'resource': 'microphone',
        'activity': 'active',
        'confidence': 'high',
        'risk': 'expected',
        'application': 'Discord',
        'pid': 14820,
        'device': 'Shure MV7 USB Microphone',
        'started_at': DateTime.now().toUtc().subtract(const Duration(minutes: 14, seconds: 22)).toIso8601String(),
      },
      {
        'resource': 'microphone',
        'activity': 'active',
        'confidence': 'high',
        'risk': 'expected',
        'application': 'ktalk.exe',
        'pid': 16102,
        'device': 'Shure MV7 USB Microphone',
        'started_at': DateTime.now().toUtc().subtract(const Duration(minutes: 5, seconds: 11)).toIso8601String(),
      },
      {
        'resource': 'camera',
        'activity': 'active',
        'confidence': 'high',
        'risk': 'unexplained',
        'application': 'Unattributed camera stream',
        'pid': null,
        'device': 'Logitech Brio 4K',
        'started_at': DateTime.now().toUtc().subtract(const Duration(minutes: 3, seconds: 8)).toIso8601String(),
      },
      {
        'resource': 'microphone',
        'activity': 'ready',
        'confidence': 'medium',
        'risk': 'unexplained',
        'application': 'OBS Studio',
        'pid': 21104,
        'device': 'Realtek Audio Array',
        'started_at': null,
      },
    ]);
  }
  final cadence = {
    'native_ms': 750,
    'camera_inventory_ms': 3000,
    'requested_ms': null,
    'presentation_ms': 750,
  };
  return {
    'type': 'snapshot',
    'protocol_version': 10,
    'sequence': seq,
    'observed_at': now,
    'engine': {
      'version': '0.23.0',
      'platform': 'windows',
      'mode': 'operational',
      'state': degraded ? 'degraded' : 'healthy',
      'detail': degraded ? 'Camera helper unavailable' : null,
    },
    'locale': locale,
    'cadence': cadence,
    'observation_session': {
      'phase': 'idle',
      'session_id': null,
      'started_at': null,
      'path': null,
      'events_written': 0,
      'bytes_written': 0,
      'last_error': null,
      'max_bytes': 32 * 1024 * 1024,
      'origin': 'native_owner',
      'cadence': cadence,
    },
    'resources': [
      {
        'resource': 'microphone',
        'activity': active ? 'active' : 'none_observed',
        'coverage': 'complete',
        'confidence': 'high',
        'active_count': active ? 1 : 0,
        'ready_count': active ? 1 : 0,
      },
      {
        'resource': 'camera',
        'activity': active ? 'active' : degraded ? 'unknown' : 'none_observed',
        'coverage': degraded ? 'incomplete' : 'complete',
        'confidence': degraded ? null : 'high',
        'active_count': active ? 1 : 0,
        'ready_count': 0,
      },
    ],
    'accesses': accesses,
    'collectors': [
      {'collector': 'wasapi', 'state': 'healthy', 'detail': null},
      {'collector': 'privacy_store', 'state': 'healthy', 'detail': null},
      {
        'collector': 'sensor_activity',
        'state': degraded ? 'degraded' : 'healthy',
        'detail': 'Windows sensor streaming reports; cameras or capture paths not exposed by this API still rely on privacy intervals. No camera media is opened.',
      },
      {'collector': 'module_scanner', 'state': 'healthy', 'detail': null},
    ],
    'observation_gaps': degraded ? ['camera'] : <String>[],
    'protection': {
      'microphone': {
        'state': (active || idle) ? 'unmuted' : 'muted',
        'requested': !(active || idle),
        'service_active': !(active || idle),
        'detail': null,
      },
      'camera': {
        'state': (active || idle) ? 'allowed' : 'blocked',
        'requested': !(active || idle),
        'service_active': !(active || idle),
        'detail': null,
      },
    },
    'diagnostics': <String>[],
    'truncated': false,
    'controls': {
      'session': _session,
      'microphone': {
        'can_enable': active || idle,
        'can_release': !(active || idle),
        'current_requested': !(active || idle),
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
          'theme': dark ? 'dark' : 'light',
          'advanced': advanced,
          'last_page': page,
          'onboarding_seen': true,
        },
        'automatic_updates': true,
        'last_automatic_check': '2026-12-25T01:12:00Z',
        'monochrome_icons': false,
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
    'consultation': {
      'available': true,
      'reason': null,
      'result': consultationResult,
    },
  };
}

Map<String, dynamic>? _mockReply(Map<String, dynamic> req) {
  final rid = req['id'];
  final op = req['operation'] as Map<String, dynamic>;
  final kind = op['kind'] as String;
  final now = DateTime.now().toUtc().toIso8601String();
  final base = <String, dynamic>{
    'id': rid,
    'state': 'succeeded',
    'code': null,
    'detail': null,
    'operation': kind,
    'history': null,
    'diagnostics': null,
    'autostart': null,
    'tools': null,
  };
  if (kind == 'history') {
    base['history'] = {
      'ordering': 'recorded_newest_first',
      'events': [
        {'observed_at': '2026-12-25T02:58:14Z', 'resource': 'microphone', 'activity': 'active', 'action': 'start', 'confidence': 'high', 'application': 'Discord', 'pid': 14820},
        {'observed_at': '2026-12-25T02:55:02Z', 'resource': 'camera', 'activity': 'active', 'action': 'start', 'confidence': 'high', 'application': 'Zoom Workplace', 'pid': 9204},
        {'observed_at': '2026-12-25T02:41:19Z', 'resource': 'camera', 'activity': 'active', 'action': 'stop', 'confidence': 'high', 'application': 'Microsoft Teams', 'pid': 18230},
        {'observed_at': '2026-12-25T02:15:44Z', 'resource': 'microphone', 'activity': 'active', 'action': 'start', 'confidence': 'medium', 'application': 'Google Chrome', 'pid': 6544},
        {'observed_at': '2026-12-25T01:49:10Z', 'resource': 'microphone', 'activity': 'ready', 'action': 'start', 'confidence': 'low', 'application': 'OBS Studio', 'pid': 21104},
        {'observed_at': '2026-12-25T01:32:08Z', 'resource': 'camera', 'activity': 'active', 'action': 'start', 'confidence': 'unknown', 'application': 'Unattributed camera stream', 'pid': null},
        {'observed_at': '2026-12-25T01:20:05Z', 'resource': 'microphone', 'activity': 'active', 'action': 'stop', 'confidence': 'high', 'application': 'Discord', 'pid': 14820},
        {'observed_at': '2026-12-24T22:18:33Z', 'resource': 'camera', 'activity': 'active', 'action': 'start', 'confidence': 'high', 'application': 'Zoom Workplace', 'pid': 4412},
      ],
      'next_cursor': 'cursor-2',
      'incomplete': false,
      'issues': <String>[],
    };
    return base;
  }
  if (kind == 'autostart_status') {
    base['autostart'] = {'enabled': false, 'writable': true, 'reason': null};
    return base;
  }
  if (kind == 'diagnostics') {
    base['diagnostics'] = {
      'engine_version': '0.23.0',
      'platform': 'windows',
      'observed_at': now,
      'incomplete': false,
      'checks': [
        {'name': 'wasapi', 'status': 'ok', 'detail': 'Audio endpoint enumeration healthy (2 capture devices).', 'remedy': null},
        {'name': 'privacy_store', 'status': 'ok', 'detail': 'HKCU CapabilityAccessManager readable.', 'remedy': null},
        {'name': 'sensor_activity', 'status': 'warning', 'detail': 'Sensor streaming API reports partial coverage for virtual cameras.', 'remedy': null},
      ],
      'limitations': ['No audio or video content is ever opened or recorded.'],
    };
    return base;
  }
  if (kind == 'tools') {
    final action = (op['request'] as Map<String, dynamic>)['action'] as String;
    if (action == 'settings_m3_get') {
      base['tools'] = {
        'outcome': 'completed',
        'control': null,
        'token': null,
        'error': null,
        'state': null,
        'data': {
          'settings_m3': {
            'detailed_notifications': false,
            'sound_enabled': true,
            'sound_mic_start': true,
            'sound_cam_start': true,
            'sound_stop': false,
            'sound_protection': true,
            'network_correlation_enabled': true,
          },
        },
      };
      return base;
    }
    if (action == 'network_status') {
      base['tools'] = {
        'outcome': 'completed',
        'control': null,
        'token': null,
        'error': null,
        'state': null,
        'data': {
          'network_correlation': {
            'enabled': true,
            'supported': true,
            'mechanism': 'windows_iphlpapi_socket_table',
            'disclaimer': 'Simultaneous network activity does not prove audio or video transmission.',
            'observed_at': now,
            'processes': [
              {
                'pid': 14820,
                'application': 'Discord',
                'friendly_name': 'Discord',
                'resources': ['microphone'],
                'sockets': {'tcp_established': 4, 'tcp_listening': 0, 'udp_sockets': 2, 'remote_endpoints': 3},
                'status': 'simultaneous_network_activity',
              },
            ],
          },
        },
      };
      return base;
    }
    if (action == 'rules_status') {
      base['tools'] = {
        'outcome': 'completed',
        'control': null,
        'token': null,
        'error': null,
        'state': null,
        'data': {
          'rules_overview': {
            'capabilities': {
              'platform': 'windows',
              'packaged_per_app_supported': true,
              'unpackaged_per_app_supported': false,
              'active_stream_interrupt_supported': false,
              'temporary_rules_supported': true,
              'persistent_rules_supported': true,
              'requires_elevation': false,
              'microphone_global_state': 'Allow',
              'camera_global_state': 'Allow',
              'mechanism': 'windows_capability_access_manager_consent_store',
              'limitations': [
                'Classic Win32 (NonPackaged) desktop executables are not blocked per app by Windows ConsentStore.',
              ],
            },
            'apps': [
              {
                'app': {
                  'kind': 'windows_package_family',
                  'id': 'TelegramMessengerLLP.TelegramDesktop_t4vj0pshhgkwm',
                  'display_name': 'Telegram Desktop',
                },
                'controllable': true,
                'microphone_consent': 'Allow',
                'camera_consent': 'Deny',
                'unavailable_reason': null,
              },
              {
                'app': {
                  'kind': 'windows_package_family',
                  'id': 'Microsoft.WindowsCamera_8wekyb3d8bbwe',
                  'display_name': 'Windows Camera',
                },
                'controllable': true,
                'microphone_consent': 'Allow',
                'camera_consent': 'Allow',
                'unavailable_reason': null,
              },
              {
                'app': {
                  'kind': 'windows_package_family',
                  'id': 'Microsoft.VisualStudioCode_8wekyb3d8bbwe',
                  'display_name': 'Visual Studio Code',
                },
                'controllable': true,
                'microphone_consent': null,
                'camera_consent': null,
                'unavailable_reason': null,
              },
              {
                'app': {
                  'kind': 'windows_non_packaged_exe',
                  'id': r'C:\Users\demo\AppData\Local\Programs\ktalk\ktalk.exe',
                  'display_name': 'Kontur Talk',
                },
                'controllable': false,
                'microphone_consent': 'Observed',
                'camera_consent': 'Observed',
                'unavailable_reason': 'Classic Win32 apps cannot be blocked per app by Windows ConsentStore.',
              },
            ],
            'rules': [
              {
                'id': 'rule-telegram-cam',
                'app': {
                  'kind': 'windows_package_family',
                  'id': 'TelegramMessengerLLP.TelegramDesktop_t4vj0pshhgkwm',
                  'display_name': 'Telegram Desktop',
                },
                'resource': 'camera',
                'requested': 'deny',
                'effective': 'applied',
                'origin': 'gui',
                'created_at': '2026-12-25T10:15:00Z',
                'expires_at': '2026-12-25T14:15:00Z',
                'backups': {
                  'camera': {
                    'previous_value': 'Allow',
                    'owned_write': true,
                  },
                },
                'detail': null,
              },
            ],
          },
        },
      };
      return base;
    }
    if (action == 'controls') {
      base['tools'] = {
        'outcome': 'completed',
        'control': null,
        'token': null,
        'error': null,
        'state': {
          'microphone': 'unmuted',
          'microphone_scope': 'windows_endpoint_sdk_mute',
          'microphone_error': null,
          'camera': 'allowed',
          'camera_scope': 'windows_pnp_camera',
          'camera_error': null,
          'can_mute': true,
          'can_restore': false,
          'can_camera': true,
          'can_resume': false,
          'can_inspect': true,
          'lock_supported': true,
          'camera_lock_supported': true,
          'lock_microphone': true,
          'lock_camera': false,
          'restore_on_unlock': true,
          'camera_requested': false,
          'camera_service': false,
          'camera_present': 1,
          'camera_pending': 0,
        },
        'data': {
          'enforcement_runtime': {
            'enabled': true,
            'generation': 1,
            'accepted_requests': 3,
            'failed_requests': 0,
            'last_error': null,
            'scope': 'Session-scoped automatic policy enforcement.',
          },
          'exit': {
            'ready': true,
            'requested': false,
            'scope': 'Ends the resident owner process cleanly.',
          },
        },
      };
      return base;
    }
  }
  return null;
}

List<int> _encode(Map<String, dynamic> value) => [...utf8.encode(jsonEncode(value)), 10];

void main() {
  final outDir = Platform.environment['MCW_RENDER_DIR'] ?? '';
  if (outDir.isEmpty) {
    test('skip visual capture when MCW_RENDER_DIR is unset', () {});
    return;
  }

  final jobs = <(String tag, bool dark, bool adv, String page, String locale, Size size, double dpr, String scenario)>[
    ('overview_simple_dark', true, false, 'overview', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('overview_simple_light', false, false, 'overview', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('overview_idle_dark', true, false, 'overview', 'fr', const Size(1180, 760), 1.0, 'idle'),
    ('overview_protected_light', false, false, 'overview', 'fr', const Size(1180, 760), 1.0, 'protected'),
    ('overview_adv_dark', true, true, 'overview', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('overview_adv_light', false, true, 'overview', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('history_simple_dark', true, false, 'history', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('history_simple_light', false, false, 'history', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('history_adv_dark', true, true, 'history', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('settings_simple_dark', true, false, 'settings', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('settings_simple_light', false, false, 'settings', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('settings_adv_dark', true, true, 'settings', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('controls_dark', true, true, 'controls', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('diagnostics_light', false, true, 'diagnostics', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('about_dark', true, false, 'about', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('about_light', false, false, 'about', 'fr', const Size(1180, 760), 1.0, 'active'),
    ('overview_narrow_640', true, false, 'overview', 'fr', const Size(640, 480), 1.0, 'active'),
    ('overview_de_dpi125', false, true, 'overview', 'de', const Size(1180, 760), 1.25, 'active'),
    ('overview_ru_dpi150', true, true, 'overview', 'ru', const Size(1180, 760), 1.5, 'active'),
    ('overview_ja_dark', true, false, 'overview', 'ja', const Size(1180, 760), 1.0, 'active'),
    ('overview_zh_light', false, false, 'overview', 'zh', const Size(1180, 760), 1.0, 'active'),
  ];

  testWidgets('render screenshots', (tester) async {
    await tester.runAsync(_loadRealFonts);
    Directory(outDir).createSync(recursive: true);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final (tag, dark, adv, page, locale, size, dpr, scenario) in jobs) {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = Size(size.width * dpr, size.height * dpr);
      final controller = StreamController<List<int>>.broadcast();
      var seq = 0;
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: boundaryKey,
        child: MicCamWatchApp(
          dark: dark,
          initialTheme: dark ? 'dark' : 'light',
          inputStream: controller.stream,
          sendCommandOverride: (msg) async {
            if (msg['type'] == 'consultation_request') {
              final reply = _mockReply(msg['request'] as Map<String, dynamic>);
              if (reply != null) {
                controller.add(_encode(_snapshot(
                  seq: ++seq, dark: dark, advanced: adv, page: page, locale: locale,
                  scenario: scenario, consultationResult: reply,
                )));
              }
            }
          },
          onTransportDone: () {},
        ),
      ));
      controller.add(_encode(_snapshot(
        seq: ++seq, dark: dark, advanced: adv, page: page, locale: locale, scenario: scenario,
      )));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final boundary = boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await tester.runAsync(() => boundary.toImage(pixelRatio: dpr));
      final byteData = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
      await tester.runAsync(() => File('$outDir/$tag.png').writeAsBytes(byteData!.buffer.asUint8List()));
      image?.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await controller.close();
      debugPrint('RENDERED $tag.png');
    }
  });
}
