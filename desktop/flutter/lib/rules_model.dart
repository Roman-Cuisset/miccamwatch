/// Presentation DTOs for MicCamWatch v0.24.0 M2 per-application privacy rules.
/// Strictly reflects Rust-verified capabilities, ownership and readback states.
class RuleCapabilities {
  const RuleCapabilities({
    required this.platform,
    required this.packagedPerAppSupported,
    required this.unpackagedPerAppSupported,
    required this.activeStreamInterruptSupported,
    required this.temporaryRulesSupported,
    required this.persistentRulesSupported,
    required this.requiresElevation,
    required this.mechanism,
    required this.limitations,
    this.microphoneGlobalState,
    this.cameraGlobalState,
  });

  final String platform;
  final bool packagedPerAppSupported;
  final bool unpackagedPerAppSupported;
  final bool activeStreamInterruptSupported;
  final bool temporaryRulesSupported;
  final bool persistentRulesSupported;
  final bool requiresElevation;
  final String? microphoneGlobalState;
  final String? cameraGlobalState;
  final String mechanism;
  final List<String> limitations;

  factory RuleCapabilities.fromJson(Map<String, dynamic> json) => RuleCapabilities(
    platform: json['platform'] as String? ?? 'unknown',
    packagedPerAppSupported: json['packaged_per_app_supported'] == true,
    unpackagedPerAppSupported: json['unpackaged_per_app_supported'] == true,
    activeStreamInterruptSupported: json['active_stream_interrupt_supported'] == true,
    temporaryRulesSupported: json['temporary_rules_supported'] == true,
    persistentRulesSupported: json['persistent_rules_supported'] == true,
    requiresElevation: json['requires_elevation'] == true,
    microphoneGlobalState: json['microphone_global_state'] as String?,
    cameraGlobalState: json['camera_global_state'] as String?,
    mechanism: json['mechanism'] as String? ?? 'unknown',
    limitations: (json['limitations'] as List? ?? const []).whereType<String>().toList(),
  );
}

class RuleAppIdentity {
  const RuleAppIdentity({
    required this.kind,
    required this.id,
    required this.displayName,
  });

  final String kind;
  final String id;
  final String displayName;

  factory RuleAppIdentity.fromJson(Map<String, dynamic> json) => RuleAppIdentity(
    kind: json['kind'] as String? ?? 'unknown',
    id: json['id'] as String? ?? '',
    displayName: json['display_name'] as String? ?? '',
  );
}

class DiscoveredRuleApp {
  const DiscoveredRuleApp({
    required this.app,
    required this.controllable,
    this.microphoneConsent,
    this.cameraConsent,
    this.unavailableReason,
  });

  final RuleAppIdentity app;
  final bool controllable;
  final String? microphoneConsent;
  final String? cameraConsent;
  final String? unavailableReason;

  factory DiscoveredRuleApp.fromJson(Map<String, dynamic> json) => DiscoveredRuleApp(
    app: RuleAppIdentity.fromJson((json['app'] as Map).cast<String, dynamic>()),
    controllable: json['controllable'] == true,
    microphoneConsent: json['microphone_consent'] as String?,
    cameraConsent: json['camera_consent'] as String?,
    unavailableReason: json['unavailable_reason'] as String?,
  );
}

class AppPrivacyRule {
  const AppPrivacyRule({
    required this.id,
    required this.app,
    required this.resource,
    required this.requested,
    required this.effective,
    required this.origin,
    required this.createdAt,
    required this.ownsAnyWrite,
    this.expiresAt,
    this.detail,
  });

  final String id;
  final RuleAppIdentity app;
  final String resource;
  final String requested;
  final String effective;
  final String origin;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final bool ownsAnyWrite;
  final String? detail;

  factory AppPrivacyRule.fromJson(Map<String, dynamic> json) {
    final backups = (json['backups'] as Map?)?.values ?? const [];
    final owned = backups.any((entry) => entry is Map && entry['owned_write'] == true);
    return AppPrivacyRule(
      id: json['id'] as String? ?? '',
      app: RuleAppIdentity.fromJson((json['app'] as Map).cast<String, dynamic>()),
      resource: json['resource'] as String? ?? 'both',
      requested: json['requested'] as String? ?? 'deny',
      effective: json['effective'] as String? ?? 'unknown',
      origin: json['origin'] as String? ?? 'gui',
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      expiresAt: json['expires_at'] == null
          ? null
          : DateTime.tryParse(json['expires_at'] as String),
      ownsAnyWrite: owned,
      detail: json['detail'] as String?,
    );
  }
}

class RulesOverviewData {
  const RulesOverviewData({
    required this.capabilities,
    required this.rules,
    required this.apps,
  });

  final RuleCapabilities capabilities;
  final List<AppPrivacyRule> rules;
  final List<DiscoveredRuleApp> apps;

  factory RulesOverviewData.fromJson(Map<String, dynamic> json) => RulesOverviewData(
    capabilities: RuleCapabilities.fromJson(
      (json['capabilities'] as Map).cast<String, dynamic>(),
    ),
    rules: (json['rules'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => AppPrivacyRule.fromJson(m.cast<String, dynamic>()))
        .toList(),
    apps: (json['apps'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => DiscoveredRuleApp.fromJson(m.cast<String, dynamic>()))
        .toList(),
  );
}
