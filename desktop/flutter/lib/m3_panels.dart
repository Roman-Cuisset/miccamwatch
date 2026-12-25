import 'package:flutter/material.dart';

import 'consultation.dart';
import 'labels.dart';
import 'theme/design_tokens.dart';
import 'theme/mcw_components.dart';
import 'theme/mcw_theme.dart';
import 'tools_model.dart';

/// M3 granular preferences for detailed notifications, sound alerts,
/// and opt-in local network metadata correlation.
class SettingsM3Panel extends StatefulWidget {
  const SettingsM3Panel({
    super.key,
    required this.client,
    required this.locale,
  });

  final ConsultationClient client;
  final String locale;

  @override
  State<SettingsM3Panel> createState() => _SettingsM3PanelState();
}

class _SettingsM3PanelState extends State<SettingsM3Panel> {
  Map<String, dynamic>? _values;
  String? _error;
  bool _busy = false;

  ConsultationClient get client => widget.client;
  Labels get l => Labels(widget.locale);

  @override
  void initState() {
    super.initState();
  }

  @override
  void didUpdateWidget(covariant SettingsM3Panel oldWidget) {
    super.didUpdateWidget(oldWidget);
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy || !client.canRequest) return;
    final session = client.session;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final report = await client.requestTools(const ToolsRequest.settingsM3Get());
      if (!mounted || client.session != session) return;
      final raw = report.data?['settings_m3'];
      if (raw is Map<String, dynamic>) {
        setState(() {
          _values = Map<String, dynamic>.from(raw);
          _error = report.error;
        });
      }
    } catch (e) {
      if (mounted && client.session == session) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _update(String key, bool value) async {
    if (_busy || !client.canRequest) return;
    final session = client.session;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final report = await client.requestTools(
        ToolsRequest.settingsM3Set({key: value}),
      );
      if (!mounted || client.session != session) return;
      final raw = report.data?['settings_m3'];
      if (raw is Map<String, dynamic>) {
        setState(() {
          _values = Map<String, dynamic>.from(raw);
          _error = report.error;
        });
      }
    } catch (e) {
      if (mounted && client.session == session) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final vals = _values;
    final canEdit = !_busy && client.canRequest && vals != null;
    final soundMaster = vals?['sound_enabled'] == true;

    return McwSurface(
      padding: const EdgeInsets.symmetric(horizontal: McwSpace.cardPadding, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l['m3SettingsTitle'], style: c.cardTitle),
                    const SizedBox(height: 2),
                    Text(l['m3SettingsSubtitle'], style: c.muted),
                  ],
                ),
                OutlinedButton.icon(
                  key: const ValueKey('settings.m3.refresh'),
                  style: mcwSecondaryButtonStyle(context, compact: true),
                  onPressed: !_busy && client.canRequest ? _load : null,
                  icon: const Icon(Icons.refresh, size: 14),
                  label: Text(l['queryRefresh']),
                ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) ...[
            const SizedBox(height: 6),
            McwNoticeBanner(text: _error!, tone: McwStatusTone.active),
            const SizedBox(height: 6),
          ],
          if (vals != null) ...[
            Divider(color: c.borderSubtle, height: 1),
            McwSwitchRow(
              title: Text(l['m3DetailedNotifications'], style: c.body.copyWith(fontWeight: FontWeight.w500)),
              subtitle: Text(l['m3DetailedNotificationsDesc'], style: c.muted),
              value: vals['detailed_notifications'] == true,
              onChanged: canEdit ? (v) => _update('detailed_notifications', v) : null,
            ),
            Divider(color: c.borderSubtle, height: 1),
            McwSwitchRow(
              title: Text(l['m3NetworkCorrelation'], style: c.body.copyWith(fontWeight: FontWeight.w500)),
              subtitle: Text(l['m3NetworkCorrelationDesc'], style: c.muted),
              value: vals['network_correlation_enabled'] == true,
              onChanged: canEdit ? (v) => _update('network_correlation_enabled', v) : null,
            ),
            Divider(color: c.borderSubtle, height: 1),
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              child: Text(l['m3SoundAlertsTitle'], style: c.sectionLabel),
            ),
            McwSwitchRow(
              title: Text(l['m3SoundMicStart'], style: c.body),
              value: vals['sound_mic_start'] == true,
              onChanged: canEdit && soundMaster ? (v) => _update('sound_mic_start', v) : null,
            ),
            McwSwitchRow(
              title: Text(l['m3SoundCamStart'], style: c.body),
              value: vals['sound_cam_start'] == true,
              onChanged: canEdit && soundMaster ? (v) => _update('sound_cam_start', v) : null,
            ),
            McwSwitchRow(
              title: Text(l['m3SoundStop'], style: c.body),
              value: vals['sound_stop'] == true,
              onChanged: canEdit && soundMaster ? (v) => _update('sound_stop', v) : null,
            ),
            McwSwitchRow(
              title: Text(l['m3SoundProtection'], style: c.body),
              value: vals['sound_protection'] == true,
              onChanged: canEdit && soundMaster ? (v) => _update('sound_protection', v) : null,
            ),
            if (!soundMaster)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(l['m3SoundMasterHint'], style: c.caption),
              ),
          ],
        ],
      ),
    );
  }
}

/// Opt-in metadata-only local socket correlation panel (Diagnostics / Controls).
class NetworkCorrelationPanel extends StatefulWidget {
  const NetworkCorrelationPanel({
    super.key,
    required this.client,
    required this.locale,
  });

  final ConsultationClient client;
  final String locale;

  @override
  State<NetworkCorrelationPanel> createState() => _NetworkCorrelationPanelState();
}

class _NetworkCorrelationPanelState extends State<NetworkCorrelationPanel> {
  Map<String, dynamic>? _report;
  String? _error;
  bool _busy = false;

  Labels get l => Labels(widget.locale);

  Future<void> _refresh() async {
    if (_busy || !widget.client.canRequest) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.client.requestTools(const ToolsRequest.networkStatus());
      if (!mounted) return;
      final raw = res.data?['network_correlation'];
      if (raw is Map<String, dynamic>) {
        setState(() {
          _report = raw;
          _error = res.error;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final data = _report;
    final enabled = data?['enabled'] == true;
    final supported = data?['supported'] == true;
    final processes = (data?['processes'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();

    return McwSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l['m3NetworkTitle'], style: c.cardTitle),
                  const SizedBox(height: 2),
                  Text(l['m3NetworkSubtitle'], style: c.muted),
                ],
              ),
              OutlinedButton.icon(
                style: mcwSecondaryButtonStyle(context),
                onPressed: !_busy && widget.client.canRequest ? _refresh : null,
                icon: const Icon(Icons.refresh, size: McwSize.iconSm),
                label: Text(l['queryRefresh']),
              ),
            ],
          ),
          const SizedBox(height: 10),
          McwNoticeBanner(
            text: l['m3NetworkDisclaimer'],
            tone: McwStatusTone.info,
            icon: Icons.info_outline,
          ),
          if (_busy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            McwNoticeBanner(text: _error!, tone: McwStatusTone.active),
          ],
          if (data == null && !_busy) ...[
            const SizedBox(height: 8),
            Text(l['m3NetworkOnDemand'], style: c.muted),
          ] else if (data != null && !enabled) ...[
            const SizedBox(height: 8),
            Text(l['m3NetworkDisabledHint'], style: c.muted),
          ] else if (data != null && !supported) ...[
            const SizedBox(height: 8),
            Text(l['m3NetworkUnsupported'], style: c.muted),
          ] else if (processes.isEmpty) ...[
            const SizedBox(height: 8),
            McwEmptyState(
              icon: Icons.lan_outlined,
              message: l['m3NetworkEmpty'],
            ),
          ] else ...[
            const SizedBox(height: 10),
            for (var i = 0; i < processes.length; i++) ...[
              if (i > 0) Divider(color: c.borderSubtle, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${processes[i]['friendly_name'] ?? processes[i]['application']} (PID ${processes[i]['pid']})',
                      style: c.bodyStrong,
                    ),
                    Text(
                      processes[i]['sockets'] is Map<String, dynamic>
                          ? 'TCP ${(processes[i]['sockets'] as Map)['tcp_established']} · UDP ${(processes[i]['sockets'] as Map)['udp_sockets']}'
                          : l['unknown'],
                      style: c.numeric.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
