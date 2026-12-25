import 'package:flutter/material.dart';

import 'app_names.dart';
import 'labels.dart';
import 'snapshot.dart' show riskNames;
import 'theme/design_tokens.dart';
import 'theme/mcw_components.dart';
import 'theme/mcw_theme.dart';

/// View state only. No commands, collector configuration or security decisions.
class ObservationView extends StatelessWidget {
  const ObservationView({
    super.key,
    required this.accesses,
    required this.locale,
    required this.resource,
    required this.minimumRisk,
    required this.includeReady,
    required this.onResource,
    required this.onMinimumRisk,
    required this.onIncludeReady,
    this.advanced = true,
  });

  final List<Map<String, dynamic>> accesses;
  final String locale, resource;
  final int minimumRisk;
  final bool includeReady;
  final bool advanced;
  final ValueChanged<String> onResource;
  final ValueChanged<int> onMinimumRisk;
  final ValueChanged<bool> onIncludeReady;

  @override
  Widget build(BuildContext context) {
    final l = Labels(locale);
    final c = McwColors.of(context);
    final now = DateTime.now().toUtc();
    final rows = <Widget>[];
    final filtered = <({int index, Map<String, dynamic> access})>[];

    for (var i = 0; i < accesses.length; i++) {
      final access = accesses[i];
      final kind = access['resource'] as String;
      final activity = access['activity'] as String;
      final risk = access['risk'] as String;
      if (!advanced && activity != 'active') continue;
      if (advanced &&
          ((resource != 'all' && kind != resource) ||
              (!includeReady && activity == 'ready') ||
              riskNames.indexOf(risk) < minimumRisk)) {
        continue;
      }
      filtered.add((index: i, access: access));
    }

    for (var rowIdx = 0; rowIdx < filtered.length; rowIdx++) {
      final item = filtered[rowIdx];
      final access = item.access;
      final kind = access['resource'] as String;
      final activity = access['activity'] as String;
      final risk = access['risk'] as String;
      final isActive = activity == 'active';
      final isMic = kind == 'microphone';
      final startedRaw = access['started_at'] as String?;
      final startedAt = startedRaw == null ? null : DateTime.tryParse(startedRaw);
      final duration = isActive && startedAt != null
          ? formatElapsedDuration(startedAt, now)
          : null;
      final riskTone = switch (risk) {
        'expected' => McwStatusTone.protected,
        'blocked' => McwStatusTone.protected,
        'suspicious' => McwStatusTone.active,
        _ => McwStatusTone.warning,
      };
      final rawApp = access['application'] as String;
      final displayApp = rawApp == 'Unattributed camera stream'
          ? l['unattributedCameraStream']
          : (advanced
              ? rawApp
              : friendlyAppName(rawApp, unattributedFallback: l['unidentifiedApp']));
      rows.add(
        Semantics(
          identifier: 'observations.row.$kind.$activity.$risk.${item.index}',
          child: McwApplicationRow(
            icon: isMic
                ? (isActive ? Icons.mic : Icons.mic_none)
                : (isActive ? Icons.videocam : Icons.videocam_outlined),
            iconTone: isActive
                ? McwStatusTone.active
                : activity == 'ready'
                    ? McwStatusTone.warning
                    : McwStatusTone.unknown,
            name: displayApp,
            summary:
                '${l[kind]} · ${l[activity == 'ready' ? 'readyUnconfirmed' : activity]}'
                '${advanced ? ' · PID ${access['pid'] ?? '—'}' : ''}',
            durationLabel: duration,
            badges: [
              if (advanced)
                McwStatusBadge(
                  label: l['risk_$risk'],
                  tone: riskTone,
                  compact: true,
                ),
            ],
            details: [
              if (advanced)
                Text(
                  '${l['confidence']}: ${l[access['confidence'] as String? ?? 'unknown']}',
                  style: c.muted,
                ),
              if (access['device'] != null)
                Text(access['device'] as String, style: c.muted),
              if (advanced && startedAt != null)
                Text(
                  formatLocalDateTime(context, startedAt),
                  style: c.numeric.copyWith(fontSize: 11, color: c.textMuted),
                ),
            ],
            showDivider: rowIdx < filtered.length - 1,
          ),
        ),
      );
    }

    Widget choice(String id, String label, bool selected, VoidCallback select) => Semantics(
      identifier: id,
      child: ChoiceChip(
        key: ValueKey(id),
        label: Text(label),
        selected: selected,
        onSelected: (value) {
          if (value) select();
        },
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (advanced) ...[
          const SizedBox(height: 2),
          Text(l['viewFilterScope'], style: c.muted),
          const SizedBox(height: McwSpace.sm + 2),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final kind in const ['all', 'microphone', 'camera'])
                    choice(
                      'observations.resource.$kind',
                      l[kind == 'all' ? 'viewAllResources' : kind],
                      resource == kind,
                      () => onResource(kind),
                    ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(l['minimumRiskAssessment'], style: c.muted),
                  for (var i = 0; i < riskNames.length; i++)
                    choice(
                      'observations.risk.${riskNames[i]}',
                      l['risk_${riskNames[i]}'],
                      minimumRisk == i,
                      () => onMinimumRisk(i),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Semantics(
            identifier: 'observations.includeReady',
            child: McwSwitchRow(
              tileKey: const ValueKey('observations.includeReady'),
              title: Text(l['viewIncludeReady'], style: c.body),
              value: includeReady,
              onChanged: onIncludeReady,
            ),
          ),
          Text(l['applicationPolicyScope'], style: c.muted),
          const SizedBox(height: McwSpace.sm),
          Divider(color: c.borderSubtle, height: 1),
        ],
        if (rows.isEmpty)
          McwEmptyState(
            icon: Icons.radar_outlined,
            message: l['emptyAppsTitle'],
            detail: advanced ? l['viewNoMatchingRows'] : l['emptyAppsDetail'],
          )
        else
          ...rows,
      ],
    );
  }
}
