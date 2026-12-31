import 'session_model.dart';

import 'package:flutter/foundation.dart' show mapEquals;

/// These are intentions. Only Rust can authorize them and confirm their effect.
class NativeControl {
  const NativeControl._(this.kind, this.parameters);
  factory NativeControl.action(String kind) {
    if (!const {'microphone_mute', 'microphone_restore', 'camera_block',
      'camera_allow', 'camera_resume', 'camera_inspect', 'quit_engine'}.contains(kind)) {
      throw ArgumentError.value(kind, 'kind');
    }
    return NativeControl._(kind, const {});
  }
  factory NativeControl.lock({required bool microphone, required bool camera,
      required bool restore}) => NativeControl._('lock_policy', Map.unmodifiable({
    'microphone': microphone, 'camera': camera, 'restore': restore,
  }));
  factory NativeControl.terminate(int pid) {
    if (pid <= 4 || pid > 0xffffffff) throw ArgumentError.value(pid, 'pid');
    return NativeControl._('terminate', Map.unmodifiable({'pid': pid}));
  }
  factory NativeControl.closeApplication(int pid) {
    if (pid <= 4 || pid > 0xffffffff) throw ArgumentError.value(pid, 'pid');
    return NativeControl._('close_application', Map.unmodifiable({'pid': pid}));
  }
  factory NativeControl.enforcement(bool enabled) =>
      NativeControl._('automatic_enforcement', Map.unmodifiable({'enabled': enabled}));
  factory NativeControl.restoreLegacyCamera(String instanceId) {
    if (instanceId.trim().isEmpty || instanceId.length > 2048 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(instanceId)) {
      throw ArgumentError.value(instanceId, 'instanceId');
    }
    return NativeControl._('camera_restore_legacy', Map.unmodifiable({'instance_id': instanceId}));
  }
  final String kind;
  final Map<String, dynamic> parameters;
  Map<String, dynamic> toJson() => {'kind': kind, ...parameters};
  factory NativeControl.fromJson(dynamic value) {
    if (value is! Map<String, dynamic> || value['kind'] is! String) {
      throw const FormatException('Invalid native control');
    }
    final kind = value['kind'] as String;
    if (kind == 'lock_policy') {
      final data = _object(value, {'kind', 'microphone', 'camera', 'restore'});
      return NativeControl.lock(microphone: _bool(data['microphone']),
        camera: _bool(data['camera']), restore: _bool(data['restore']));
    }
    if (kind == 'terminate' || kind == 'close_application') {
      final data = _object(value, {'kind', 'pid'});
      final pid = _int(data['pid'], 5, 0xffffffff);
      return kind == 'terminate' ? NativeControl.terminate(pid) : NativeControl.closeApplication(pid);
    }
    if (kind == 'automatic_enforcement') {
      final data = _object(value, {'kind', 'enabled'});
      return NativeControl.enforcement(_bool(data['enabled']));
    }
    if (kind == 'camera_restore_legacy') {
      final data = _object(value, {'kind', 'instance_id'});
      try { return NativeControl.restoreLegacyCamera(_text(data['instance_id'], 2048)); }
      on ArgumentError { throw const FormatException('Invalid camera instance'); }
    }
    _object(value, {'kind'});
    try { return NativeControl.action(kind); }
    on ArgumentError { throw const FormatException('Unknown native control'); }
  }
  @override
  bool operator ==(Object other) => other is NativeControl &&
      kind == other.kind && mapEquals(parameters, other.parameters);
  @override
  int get hashCode => Object.hash(kind, Object.hashAllUnordered(parameters.entries
      .map((entry) => Object.hash(entry.key, entry.value))));
}

class ToolsRequest {
  const ToolsRequest._(this.action, this.parameters, {this.control});
  const ToolsRequest.controls() : this._('controls', const {});
  const ToolsRequest.exitStatus() : this._('exit_status', const {});
  const ToolsRequest.sessionStatus() : this._('session_status', const {});
  const ToolsRequest.sessionStop() : this._('session_stop', const {});
  ToolsRequest.sessionStart(int ms) : this._('session_start', {'requested_ms': ms});
  ToolsRequest.sessionCadence(int ms) : this._('session_cadence', {'requested_ms': ms});
  ToolsRequest.sessionConfirm(String token) : this._(
      'session_confirm', {'token': token, 'consent': 'confirm_observation_session'});
  const ToolsRequest.devices() : this._('devices', const {});
  const ToolsRequest.paths() : this._('paths', const {});
  const ToolsRequest.policy() : this._('policy', const {});
  const ToolsRequest.maintenance() : this._('maintenance', const {});
  const ToolsRequest.checkUpdates() : this._('check_updates', const {});
  const ToolsRequest.rulesStatus() : this._('rules_status', const {});
  factory ToolsRequest.rulesBlock(String appId, String resource, {int? durationMinutes}) =>
      ToolsRequest._(
        'rules_block',
        Map.unmodifiable({
          'app_id': appId,
          'resource': resource,
          'duration_minutes': durationMinutes,
        }),
      );
  factory ToolsRequest.rulesRemove(String ruleId) =>
      ToolsRequest._('rules_remove', Map.unmodifiable({'rule_id': ruleId}));
  const ToolsRequest.networkStatus() : this._('network_status', const {});
  const ToolsRequest.busyDiagnostics() : this._('busy_diagnostics', const {});
  factory ToolsRequest.appIcons(List<String> paths) =>
      ToolsRequest._('app_icons', Map.unmodifiable({'paths': paths}));
  const ToolsRequest.settingsM3Get() : this._('settings_m3_get', const {});
  factory ToolsRequest.settingsM3Set(Map<String, bool> values) =>
      ToolsRequest._('settings_m3_set', Map.unmodifiable(values));
  const ToolsRequest.favoritesList() : this._('favorites_list', const {});
  factory ToolsRequest.favoritesAdd({
    required String appId,
    required String displayName,
    required String kind,
  }) =>
      ToolsRequest._(
        'favorites_add',
        Map.unmodifiable({
          'app_id': appId,
          'display_name': displayName,
          'kind': kind,
        }),
      );
  factory ToolsRequest.favoritesRemove(String appId) =>
      ToolsRequest._('favorites_remove', Map.unmodifiable({'app_id': appId}));
  const ToolsRequest.appAlertsList() : this._('app_alerts_list', const {});
  factory ToolsRequest.appAlertsSet({
    required String appId,
    required String displayName,
    bool? micNotifications,
    bool? camNotifications,
    bool? soundStart,
    bool? soundStop,
  }) =>
      ToolsRequest._(
        'app_alerts_set',
        Map.unmodifiable({
          'app_id': appId,
          'display_name': displayName,
          'mic_notifications': micNotifications,
          'cam_notifications': camNotifications,
          'sound_start': soundStart,
          'sound_stop': soundStop,
        }),
      );
  factory ToolsRequest.appAlertsReset(String appId) =>
      ToolsRequest._('app_alerts_reset', Map.unmodifiable({'app_id': appId}));
  const ToolsRequest.shortcutsGet() : this._('shortcuts_get', const {});
  factory ToolsRequest.shortcutsSet({
    String? openApp,
    String? manualLock,
    String? quickControls,
  }) =>
      ToolsRequest._(
        'shortcuts_set',
        Map.unmodifiable({
          'open_app': openApp,
          'manual_lock': manualLock,
          'quick_controls': quickControls,
        }),
      );
  const ToolsRequest.privacyLockStatus() : this._('privacy_lock_status', const {});
  factory ToolsRequest.privacyLockEnable({int? expectedGeneration}) =>
      ToolsRequest._(
        'privacy_lock_enable',
        Map.unmodifiable({'expected_generation': expectedGeneration}),
      );
  factory ToolsRequest.privacyLockDisable({int? expectedGeneration}) =>
      ToolsRequest._(
        'privacy_lock_disable',
        Map.unmodifiable({'expected_generation': expectedGeneration}),
      );
  const ToolsRequest.clearHistory() : this._('clear_history', const {
    'confirmation': 'clear_only_recorded_history',
  });
  factory ToolsRequest.application(int pid) {
    _int(pid, 2, 0xffffffff);
    return ToolsRequest._('application', Map.unmodifiable({'pid': pid}));
  }
  factory ToolsRequest.applicationNext(String cursor) {
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(cursor)) throw ArgumentError.value(cursor, 'cursor');
    return ToolsRequest._('application_next', Map.unmodifiable({'cursor': cursor}));
  }
  factory ToolsRequest.validatePolicy(String? path) {
    if (path != null && (path.isEmpty || path.length > 4096 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(path))) {
      throw ArgumentError.value(path, 'path');
    }
    return ToolsRequest._('validate_policy', Map.unmodifiable({'path': path}));
  }
  factory ToolsRequest.prepare(NativeControl control) =>
      ToolsRequest._('prepare', Map<String, dynamic>.unmodifiable({
        'control': Map<String, dynamic>.unmodifiable(control.toJson()),
      }), control: control);
  factory ToolsRequest.commit(NativeReport prepared) {
    if (prepared.outcome != 'prepared' || prepared.token == null) {
      throw ArgumentError('A current native confirmation is required');
    }
    return ToolsRequest._('commit', Map.unmodifiable({'token': prepared.token,
      'confirmation': 'apply_prepared_native_action'}), control: prepared.control);
  }
  final String action;
  final Map<String, dynamic> parameters;
  final NativeControl? control;
  Map<String, dynamic> toJson() => {'action': action, ...parameters};
}

class NativeState {
  NativeState._(this.values);
  final Map<String, dynamic> values;
  String text(String key) => values[key] as String;
  bool flag(String key) => values[key] as bool;
  String? issue(String key) => values[key] as String?;
  factory NativeState.fromJson(dynamic value) {
    const texts = {'microphone', 'microphone_scope', 'camera', 'camera_scope'};
    const issues = {'camera_error', 'microphone_error'};
    const flags = {'can_mute', 'can_restore', 'can_camera', 'can_resume',
      'can_inspect', 'lock_microphone', 'lock_camera', 'restore_on_unlock',
      'lock_supported', 'camera_lock_supported'};
    final data = _object(value, {...texts, ...issues, ...flags,
      'camera_requested', 'camera_service', 'camera_present', 'camera_pending'});
    for (final key in texts) { _text(data[key], 1024); }
    if (!const {'windows_endpoint_sdk_mute','linux_pipewire_input_mute','macos_coreaudio_input_mute'}.contains(data['microphone_scope']) ||
        !const {'windows_pnp_camera','linux_uvc_camera','macos_owned_camera_profile'}.contains(data['camera_scope'])) {
      throw const FormatException('Unknown native capability scope');
    }
    for (final key in issues) {
      if (data[key] != null) _text(data[key], 1024);
    }
    for (final key in flags) { _bool(data[key]); }
    for (final key in ['camera_requested', 'camera_service']) {
      if (data[key] != null) _bool(data[key]);
    }
    for (final key in ['camera_present', 'camera_pending']) {
      if (data[key] != null) _int(data[key], 0, 0x7fffffff);
    }
    return NativeState._(Map.unmodifiable(data));
  }
}

class EnforcementStatus {
  EnforcementStatus._(this.enabled, this.generation, this.accepted, this.failed, this.error);
  final bool enabled;
  final int generation;
  final int accepted;
  final int failed;
  final String? error;
  factory EnforcementStatus.fromJson(dynamic value) {
    final data = _object(value, {'enabled', 'generation', 'accepted_requests',
      'failed_requests', 'last_error', 'scope'});
    _text(data['scope'], 1024);
    return EnforcementStatus._(_bool(data['enabled']), _int(data['generation'], 0, 0x7fffffffffffffff),
      _int(data['accepted_requests'], 0, 0x7fffffffffffffff),
      _int(data['failed_requests'], 0, 0x7fffffffffffffff),
      data['last_error'] == null ? null : _text(data['last_error'], 1024));
  }
}

class ExitStatus {
  ExitStatus._(this.ready, this.requested);
  final bool ready;
  final bool requested;
  factory ExitStatus.fromJson(dynamic value) {
    final data = _object(value, {'ready', 'requested', 'scope'});
    _text(data['scope'], 1024);
    final ready = _bool(data['ready']);
    final requested = _bool(data['requested']);
    if (ready && requested) throw const FormatException('Exit status is inconsistent');
    return ExitStatus._(ready, requested);
  }
}

class ApplicationPage {
  ApplicationPage._();
  factory ApplicationPage.fromJson(Map<String, dynamic> data) {
    final index = _int(data['access_index'], 1, 0x7fffffffffffffff);
    final count = _int(data['access_count'], 1, 0x7fffffffffffffff);
    final cursor = data['next_cursor'];
    if (index > count || (cursor != null &&
        (cursor is! String || !RegExp(r'^[0-9a-f]{32}$').hasMatch(cursor))) ||
        (index < count) != (cursor != null) || data['snapshot_not_live'] != true) {
      throw const FormatException('Inconsistent observed application page');
    }
    _bool(data['process_identity_confirmed']);
    _bool(data['truncated']);
    final timestamp = _text(data['snapshot_read_at'], 64);
    if (DateTime.tryParse(timestamp) == null) throw const FormatException('Invalid snapshot time');
    return ApplicationPage._();
  }
}

class MaintenanceView {
  const MaintenanceView._(this.version, this.executable, this.ownerGuidance, this.releasesUrl);
  final String version, executable, releasesUrl;
  final String? ownerGuidance;
  factory MaintenanceView.fromJson(dynamic value) {
    final data = _object(value, {'version', 'executable', 'native_owner_guidance',
      'owner_guidance_available', 'transactions_available', 'reason', 'releases_url'});
    final guidance = data['native_owner_guidance'] == null
      ? null : _text(data['native_owner_guidance'], 4096);
    if ((guidance != null && guidance.trim().isEmpty) ||
        _bool(data['owner_guidance_available']) != (guidance != null) ||
        data['transactions_available'] != false || data['reason'] != 'hybrid_bundle_unqualified' ||
        data['releases_url'] != 'https://github.com/Roman-Cuisset/miccamwatch/releases') {
      throw const FormatException('Unqualified or inconsistent installation transaction');
    }
    return MaintenanceView._(_text(data['version'], 128),
      _text(data['executable'], 4096), guidance, data['releases_url'] as String);
  }
}

class ReleaseCheck {
  const ReleaseCheck._(this.currentVersion, this.tag, this.url, this.available, this.checkedAt, this.notes);
  final String currentVersion, notes;
  final String? tag, url;
  final bool available;
  final DateTime checkedAt;
  factory ReleaseCheck.fromJson(dynamic value) {
    final hasNotes = value is Map<String, dynamic> && value.containsKey('notes');
    final data = _object(value, {'current_version', 'latest_tag', 'release_url',
      'update_available', 'checked_at', 'scope', if (hasNotes) 'notes'});
    final tag = data['latest_tag'] == null ? null : _text(data['latest_tag'], 128);
    final url = data['release_url'];
    final available = _bool(data['update_available']);
    if ((tag == null ? url != null || available :
        !RegExp(r'^v[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$').hasMatch(tag) ||
        url != 'https://github.com/Roman-Cuisset/miccamwatch/releases/tag/$tag') ||
        data['scope'] != 'release_metadata_only') {
      throw const FormatException('Invalid public release identity');
    }
    final checkedAt = DateTime.tryParse(_text(data['checked_at'], 64));
    if (checkedAt == null) throw const FormatException('Invalid release check time');
    return ReleaseCheck._(_text(data['current_version'], 128), tag,
      url as String?, available, checkedAt, data['notes'] == null ? '' : _text(data['notes'], 6000));
  }
}

class CameraInspection {
  const CameraInspection._(this.observedAt, this.state, this.complete,
      this.administratorRequired, this.authorization, this.detail);
  final DateTime observedAt;
  final String state;
  final bool complete;
  final bool administratorRequired;
  final String authorization;
  final String detail;

  factory CameraInspection.fromJson(Object? value) {
    final data = _object(value, {'observed_at', 'state', 'complete_inventory',
      'administrator_required', 'authorization', 'detail'});
    final at = DateTime.tryParse(_text(data['observed_at'], 64));
    final state = _text(data['state'], 32);
    final authorization = _text(data['authorization'], 32);
    final complete = _bool(data['complete_inventory']);
    final needsAdmin = _bool(data['administrator_required']);
    final refused = authorization == 'cancelled' || authorization == 'denied';
    if (at == null || !at.isUtc ||
        !const {'allowed', 'blocked', 'system_managed', 'unknown'}.contains(state) ||
        !const {'not_requested', 'granted', 'cancelled', 'denied'}.contains(authorization) ||
        needsAdmin != (state == 'unknown' && !complete) ||
        (refused && (state != 'unknown' || complete)) ||
        (authorization == 'granted' && (state == 'unknown' || !complete))) {
      throw const FormatException('Inconsistent native camera inspection');
    }
    return CameraInspection._(
      at, state, complete, needsAdmin, authorization, _text(data['detail'], 1024),
    );
  }
}

class NativeReport {
  const NativeReport._(this.outcome, this.state, this.token, this.control,
      this.data, this.error, this.maintenance, this.releaseCheck);
  final String outcome;
  final NativeState? state;
  final String? token;
  final NativeControl? control;
  final Map<String, dynamic>? data;
  final String? error;
  final MaintenanceView? maintenance;
  final ReleaseCheck? releaseCheck;
  EnforcementStatus? get enforcement => data?['enforcement_runtime'] == null
      ? null : EnforcementStatus.fromJson(data!['enforcement_runtime']);
  ObservationSession? get observationSession => data?['observation_session'] == null
      ? null : ObservationSession.fromJson(data!['observation_session']);
  CameraInspection? get cameraInspection =>
      control?.kind == 'camera_inspect' && outcome != 'prepared' && data != null
          ? CameraInspection.fromJson(data)
          : null;
  ExitStatus? get exit => data?['exit'] == null ? null : ExitStatus.fromJson(data!['exit']);
  factory NativeReport.fromJson(dynamic value) {
    final map = _object(value, {'outcome', 'state', 'token', 'control', 'data', 'error'});
    final outcome = _text(map['outcome'], 32);
    if (!const {'prepared', 'completed', 'not_confirmed'}.contains(outcome)) {
      throw const FormatException('Unknown native result');
    }
    final token = map['token'];
    if (token != null && (token is! String ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(token))) {
      throw const FormatException('Invalid native confirmation');
    }
    final state = map['state'] == null ? null : NativeState.fromJson(map['state']);
    final control = map['control'] == null ? null : NativeControl.fromJson(map['control']);
    final error = map['error'] == null ? null : _text(map['error'], 1024);
    final rawData = map['data'];
    final observationConfirmation = rawData is Map<String, dynamic> &&
        rawData['observation_confirmation'] == true &&
        rawData['confirmation_seconds'] == 30 && rawData.length == 2;
    if (outcome == 'prepared' && (token == null || error != null ||
        (observationConfirmation
          ? control != null || state != null
          : control == null || (state == null && control.kind != 'quit_engine')))) {
      throw const FormatException('Incomplete native preparation');
    }
    if (outcome != 'prepared' && token != null) {
      throw const FormatException('Completed response retains a confirmation');
    }
    if (outcome == 'not_confirmed' && (control == null || error == null)) {
      throw const FormatException('Unconfirmed action lacks its explanation');
    }
    if (rawData != null && rawData is! Map<String, dynamic>) {
      throw const FormatException('Invalid native report data');
    }
    _boundedData(rawData, 0);
    if (control?.kind == 'close_application' && outcome == 'completed' &&
        (rawData is! Map<String, dynamic> || rawData['application_exit_confirmed'] != true)) {
      throw const FormatException('Application exit was not observed');
    }
    if (control?.kind == 'camera_inspect' && outcome != 'prepared' &&
        (rawData != null || outcome == 'completed')) {
      final inspection = CameraInspection.fromJson(rawData);
      if (outcome == 'completed' && (!inspection.complete || inspection.state == 'unknown')) {
        throw const FormatException('Incomplete inspection reported as successful');
      }
    }
    if (rawData is Map<String, dynamic> && rawData['enforcement_runtime'] != null) {
      EnforcementStatus.fromJson(rawData['enforcement_runtime']);
    }
    if (rawData is Map<String, dynamic> && rawData['observation_session'] != null) {
      ObservationSession.fromJson(rawData['observation_session']);
    }
    if (rawData is Map<String, dynamic> && rawData['exit'] != null) {
      ExitStatus.fromJson(rawData['exit']);
    }
    if (rawData is Map<String, dynamic> && rawData.containsKey('access_count')) {
      ApplicationPage.fromJson(rawData);
    }
    return NativeReport._(outcome, state, token, control,
      rawData == null ? null : Map.unmodifiable(rawData as Map<String, dynamic>), error,
      rawData?['maintenance'] == null ? null : MaintenanceView.fromJson(rawData['maintenance']),
      rawData?['release_check'] == null ? null : ReleaseCheck.fromJson(rawData['release_check']));
  }
}

Map<String, dynamic> _object(dynamic value, Set<String> keys) {
  if (value is! Map<String, dynamic> || value.length != keys.length ||
      !keys.every(value.containsKey)) {
    throw const FormatException('Invalid native object');
  }
  return value;
}
bool _bool(dynamic value) {
  if (value is! bool) throw const FormatException('Invalid native flag');
  return value;
}
int _int(dynamic value, int minimum, int maximum) {
  if (value is! int || value < minimum || value > maximum) {
    throw const FormatException('Invalid native integer');
  }
  return value;
}
String _text(dynamic value, int maximum) {
  if (value is! String || value.length > maximum) {
    throw const FormatException('Invalid native text');
  }
  return value;
}
void _boundedData(dynamic value, int depth) {
  if (depth > 10) throw const FormatException('Native report nesting too deep');
  if (value == null || value is bool || value is num) return;
  if (value is String) { _text(value, 4096); return; }
  if (value is List && value.length <= 128) {
    for (final item in value) { _boundedData(item, depth + 1); }
    return;
  }
  if (value is Map<String, dynamic> && value.length <= 64) {
    for (final entry in value.entries) {
      _text(entry.key, 1024); _boundedData(entry.value, depth + 1);
    }
    return;
  }
  throw const FormatException('Native report exceeds presentation bounds');
}
