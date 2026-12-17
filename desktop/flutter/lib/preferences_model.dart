import 'dart:convert';

/// The complete preference surface. No arbitrary settings keys cross this lane.
enum PreferenceKey {
  notificationsEnabled,
  notificationPause,
  soundEnabled,
  historyEnabled,
  desktopAppearance,
  automaticUpdates,
  monochromeIcons,
  profile;

  String get wireName => switch (this) {
    notificationsEnabled => 'notifications_enabled',
    notificationPause => 'notification_pause',
    soundEnabled => 'sound_enabled',
    historyEnabled => 'history_enabled',
    desktopAppearance => 'desktop_appearance',
    automaticUpdates => 'automatic_updates',
    monochromeIcons => 'monochrome_icons',
    profile => 'profile',
  };
}

const assessmentProfiles = ['private', 'meeting', 'development', 'balanced'];

bool isPreferenceValue(PreferenceKey key, Object? value) => switch (key) {
  PreferenceKey.profile =>
    value is String && assessmentProfiles.contains(value),
  PreferenceKey.notificationPause => value is PauseDirective,
  PreferenceKey.desktopAppearance => value is DesktopAppearance,
  _ => value is bool,
};

typedef DesktopAppearance = ({String theme, bool advanced, String lastPage,
  bool onboardingSeen});

const defaultAppearance = (theme: 'system', advanced: false,
  lastPage: 'overview', onboardingSeen: false);
const desktopThemes = ['system', 'light', 'dark'];
const desktopPages = ['overview', 'controls', 'history', 'settings', 'diagnostics', 'about'];

DesktopAppearance _appearance(Object? value) {
  final data = _object(value, const ['theme', 'advanced', 'last_page', 'onboarding_seen']);
  if (!desktopThemes.contains(data['theme']) || !desktopPages.contains(data['last_page'])) {
    throw const FormatException('Invalid desktop appearance');
  }
  return (theme: data['theme'] as String, advanced: _boolean(data['advanced']),
    lastPage: data['last_page'] as String, onboardingSeen: _boolean(data['onboarding_seen']));
}

Object? encodePreferenceValue(Object? value) {
  if (value is PauseDirective) return value.toJson();
  if (value is DesktopAppearance) {
    return {'theme': value.theme, 'advanced': value.advanced,
      'last_page': value.lastPage, 'onboarding_seen': value.onboardingSeen};
  }
  return value;
}

/// A bounded duration, not a timestamp supplied by the presentation clock.
class PauseDirective {
  const PauseDirective._(this.minutes);
  const PauseDirective.resume() : minutes = null;
  factory PauseDirective.pause(int minutes) {
    if (minutes < 1 || minutes > 10080) throw RangeError.range(minutes, 1, 10080, 'minutes');
    return PauseDirective._(minutes);
  }
  final int? minutes;
  Map<String, dynamic> toJson() => minutes == null
      ? {'kind': 'resume'} : {'kind': 'pause', 'minutes': minutes};
  factory PauseDirective.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) throw const FormatException('Invalid pause action');
    if (value['kind'] == 'resume') {
      _object(value, const ['kind']); return const PauseDirective.resume();
    }
    _object(value, const ['kind', 'minutes']);
    final minutes = value['minutes'];
    if (value['kind'] != 'pause' || minutes is! int || minutes < 1 || minutes > 10080) {
      throw const FormatException('Invalid native pause duration');
    }
    return PauseDirective.pause(minutes);
  }
  @override
  bool operator ==(Object other) => other is PauseDirective && other.minutes == minutes;
  @override
  int get hashCode => minutes.hashCode;
}

/// Immutable native state; construction validates the entire wire object.
class PreferenceView {
  const PreferenceView._({
    required this.available,
    required this.writable,
    required this.profileWritable,
    required this.values,
    required this.appliedProfile,
    required this.effects,
    required this.reason,
    required this.command,
  });

  /// No native preference observation yet; does not imply saved values.
  const PreferenceView.unavailable()
      : available = false,
        writable = false,
        profileWritable = false,
        values = null,
        appliedProfile = null,
        effects = const PreferenceEffects._(false, false, false, false),
        reason = null,
        command = null;

  final bool available;
  final bool writable;
  final bool profileWritable;
  final PreferenceValues? values;
  final String? appliedProfile;
  final PreferenceEffects effects;
  final String? reason;
  final PreferenceOutcome? command;

  factory PreferenceView.fromJson(Object? value) {
    final root = _object(value, const [
      'available', 'writable', 'profile_writable', 'values',
      'applied_profile', 'effects', 'reason', 'command',
    ]);
    final available = _boolean(root['available']);
    final writable = _boolean(root['writable']);
    final profileWritable = _boolean(root['profile_writable']);
    if ((!available && (writable || profileWritable)) ||
        (profileWritable && !writable) ||
        (available != (root['values'] != null))) {
      throw const FormatException('Inconsistent preference availability');
    }
    final applied = root['applied_profile'];
    if (applied != null) _profile(applied);
    return PreferenceView._(
      available: available,
      writable: writable,
      profileWritable: profileWritable,
      values: available ? PreferenceValues._decode(root['values']) : null,
      appliedProfile: applied as String?,
      effects: PreferenceEffects._decode(root['effects']),
      reason: _nullableText(root['reason'], 1024),
      command: root['command'] == null
          ? null : PreferenceOutcome._decode(root['command']),
    );
  }
}

class PreferenceValues {
  const PreferenceValues._(this.notificationsEnabled, this.soundEnabled,
      this.historyEnabled, this.profile, this.pauseNotificationsUntil,
      this.notificationsPaused, this.desktopAppearance, this.automaticUpdates, this.monochromeIcons,
      this.lastAutomaticCheck);

  final bool notificationsEnabled;
  final bool soundEnabled;
  final bool historyEnabled;
  final String profile;
  final DesktopAppearance? desktopAppearance;
  final bool? automaticUpdates;
  final bool? monochromeIcons;
  final DateTime? lastAutomaticCheck;

  /// Exact native text is retained for compare-and-set, never reformatted.
  final String? pauseNotificationsUntil;

  /// Evaluated by Rust; the client clock never determines pause expiry.
  final bool notificationsPaused;

  factory PreferenceValues._decode(Object? value) {
    final hasAppearance = value is Map<String, dynamic> && value.containsKey('desktop_appearance');
    final hasAutomaticUpdates = value is Map<String, dynamic> && value.containsKey('automatic_updates');
    final hasMonochromeIcons = value is Map<String, dynamic> && value.containsKey('monochrome_icons');
    final hasLastCheck = value is Map<String, dynamic> && value.containsKey('last_automatic_check');
    final values = _object(value, [
      'notifications_enabled', 'sound_enabled', 'history_enabled', 'profile',
      'pause_notifications_until', 'notifications_paused',
      if (hasAppearance) 'desktop_appearance',
      if (hasAutomaticUpdates) 'automatic_updates',
      if (hasMonochromeIcons) 'monochrome_icons',
      if (hasLastCheck) 'last_automatic_check',
    ]);
    final lastCheck = _pauseDeadline(values['last_automatic_check']);
    return PreferenceValues._(
      _boolean(values['notifications_enabled']),
      _boolean(values['sound_enabled']),
      _boolean(values['history_enabled']),
      _profile(values['profile']),
      _pauseDeadline(values['pause_notifications_until']),
      _boolean(values['notifications_paused']),
      hasAppearance ? _appearance(values['desktop_appearance']) : null,
      hasAutomaticUpdates ? _boolean(values['automatic_updates']) : null,
      hasMonochromeIcons ? _boolean(values['monochrome_icons']) : null,
      lastCheck == null ? null : DateTime.parse(lastCheck),
    );
  }

  Object? valueFor(PreferenceKey key) => switch (key) {
    PreferenceKey.notificationsEnabled => notificationsEnabled,
    PreferenceKey.notificationPause => pauseNotificationsUntil,
    PreferenceKey.soundEnabled => soundEnabled,
    PreferenceKey.historyEnabled => historyEnabled,
    PreferenceKey.profile => profile,
    PreferenceKey.desktopAppearance => desktopAppearance,
    PreferenceKey.automaticUpdates => automaticUpdates,
    PreferenceKey.monochromeIcons => monochromeIcons,
  };
}

class PreferenceEffects {
  const PreferenceEffects._(this.captureNotificationsSupported,
      this.captureSoundsSupported, this.historyRecordingSupported,
      this.historyRecordingActive);

  final bool captureNotificationsSupported;
  final bool captureSoundsSupported;
  final bool historyRecordingSupported;
  final bool historyRecordingActive;

  factory PreferenceEffects._decode(Object? value) {
    final effects = _object(value, const [
      'capture_notifications_supported', 'capture_sounds_supported',
      'history_recording_supported', 'history_recording_active',
    ]);
    final supported = _boolean(effects['history_recording_supported']);
    final active = _boolean(effects['history_recording_active']);
    if (active && !supported) {
      throw const FormatException('History active without recording support');
    }
    return PreferenceEffects._(
      _boolean(effects['capture_notifications_supported']),
      _boolean(effects['capture_sounds_supported']),
      supported,
      active,
    );
  }
}

class PreferenceOutcome {
  const PreferenceOutcome._(this.id, this.key, this.value, this.state,
      this.code, this.detail);

  final int id;
  final PreferenceKey key;
  final Object value;
  final String state;
  final String? code;
  final String? detail;

  factory PreferenceOutcome._decode(Object? value) {
    final result = _object(value, const [
      'id', 'key', 'value', 'state', 'code', 'detail',
    ]);
    final id = result['id'];
    if (id is! int || id < 1 || id > 0xffffffff) {
      throw const FormatException('Invalid preference command ID');
    }
    final keys = PreferenceKey.values.where(
        (key) => key.wireName == result['key']);
    if (keys.isEmpty) throw const FormatException('Unknown preference key');
    final key = keys.single;
    final requested = switch (key) {
      PreferenceKey.notificationPause => PauseDirective.fromJson(result['value']),
      PreferenceKey.desktopAppearance => _appearance(result['value']),
      _ => result['value'],
    };
    if (!isPreferenceValue(key, requested)) {
      throw const FormatException('Invalid preference command value');
    }
    final state = result['state'];
    if (state is! String || !const [
      'accepted', 'succeeded', 'failed', 'rejected', 'uncertain',
    ].contains(state)) {
      throw const FormatException('Unknown preference command state');
    }
    return PreferenceOutcome._(id, key, requested as Object, state,
      _nullableText(result['code'], 64),
      _nullableText(result['detail'], 1024));
  }
}

Map<String, dynamic> _object(Object? value, List<String> keys) {
  if (value is! Map<String, dynamic> || value.length != keys.length ||
      keys.any((key) => !value.containsKey(key))) {
    throw const FormatException('Invalid preference object shape');
  }
  return value;
}

bool _boolean(Object? value) {
  if (value is! bool) throw const FormatException('Invalid preference boolean');
  return value;
}

String _profile(Object? value) {
  if (value is! String || !assessmentProfiles.contains(value)) {
    throw const FormatException('Unknown assessment profile');
  }
  return value;
}

final _pauseDeadlinePattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d{1,9})?(?:Z|\+00:00)$');

String? _pauseDeadline(Object? value) {
  if (value == null) return null;
  if (value is! String) {
    throw const FormatException('Invalid native pause deadline');
  }
  final match = _pauseDeadlinePattern.firstMatch(value);
  if (match == null || DateTime.tryParse(value) == null) {
    throw const FormatException('Invalid native pause deadline');
  }
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  if (month < 1 || month > 12 || day < 1 ||
      day > DateTime.utc(year, month + 1, 0).day ||
      int.parse(match.group(4)!) > 23 ||
      int.parse(match.group(5)!) > 59 ||
      int.parse(match.group(6)!) > 59) {
    throw const FormatException('Invalid calendar pause deadline');
  }
  return value;
}

String? _nullableText(Object? value, int maximum) {
  if (value == null) return null;
  if (value is! String || utf8.encode(value).length > maximum) {
    throw const FormatException('Invalid bounded preference text');
  }
  return value;
}
