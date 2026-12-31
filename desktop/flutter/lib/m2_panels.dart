import 'package:flutter/material.dart';

import 'consultation.dart';
import 'labels.dart';
import 'theme/design_tokens.dart';
import 'theme/mcw_components.dart';
import 'theme/mcw_theme.dart';
import 'tools_model.dart';

/// Priority Windows UX: direct Camera protection reactivation inside the
/// Overview Camera card (Simple and Advanced modes). Never duplicates native
/// protection logic and never triggers UAC without explicit user click.
class CameraReactivationAction extends StatefulWidget {
  const CameraReactivationAction({
    super.key,
    required this.client,
    required this.locale,
    required this.advanced,
    this.detail,
  });

  final ConsultationClient client;
  final String locale;
  final bool advanced;
  final String? detail;

  @override
  State<CameraReactivationAction> createState() =>
      _CameraReactivationActionState();
}

class _CameraReactivationActionState extends State<CameraReactivationAction> {
  bool _inFlight = false;
  String? _feedback;
  bool _isError = false;

  Labels get l => Labels(widget.locale);

  Future<void> _reactivate() async {
    if (_inFlight || !widget.client.canRequest || !widget.client.operational) {
      return;
    }
    final session = widget.client.session;
    setState(() {
      _inFlight = true;
      _feedback = null;
      _isError = false;
    });
    try {
      final prepared = await widget.client.requestTools(
        ToolsRequest.prepare(NativeControl.action('camera_resume')),
      );
      if (!mounted || widget.client.session != session) return;
      if (prepared.outcome != 'prepared') {
        setState(() {
          _feedback = widget.advanced && prepared.error != null
              ? prepared.error
              : l['cameraReactivationFailed'];
          _isError = true;
        });
        return;
      }
      final committed = await widget.client.requestTools(
        ToolsRequest.commit(prepared),
      );
      if (!mounted || widget.client.session != session) return;
      final confirmed = committed.state?.values['camera_service'] == true;
      setState(() {
        if (confirmed) {
          _feedback = l['cameraReactivationConfirmed'];
          _isError = false;
        } else {
          _feedback = widget.advanced && committed.error != null
              ? committed.error
              : l['actionUnconfirmed'];
          _isError = true;
        }
      });
    } catch (error) {
      if (!mounted || widget.client.session != session) return;
      setState(() {
        _feedback = widget.advanced
            ? '${l['actionUnconfirmed']}\n$error'
            : l['cameraReactivationFailed'];
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _inFlight = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final mentionsReboot = (widget.detail ?? '').toLowerCase().contains('reboot') ||
        (widget.detail ?? '').toLowerCase().contains('restart');
    final explanation = widget.advanced
        ? l['cameraReactivationAdvancedBody']
        : l[mentionsReboot
            ? 'cameraReactivationSimpleBodyReboot'
            : 'cameraReactivationSimpleBody'];
    final buttonLabel = widget.advanced
        ? l['reactivateCameraUac']
        : l['reactivateProtection'];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.warningTint,
        borderRadius: McwRadius.controlBorder,
        border: Border.all(color: c.warningBorder.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 16, color: c.warningIcon),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l[widget.advanced
                      ? 'guardMissing'
                      : 'cameraNeedsReactivation'],
                  style: c.bodyStrong.copyWith(color: c.warning),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(explanation, style: c.secondary),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            key: ValueKey(widget.advanced
                ? 'overview.camera.reactivate.uac'
                : 'overview.camera.reactivate'),
            style: mcwTonalButtonStyle(context),
            onPressed: (!_inFlight &&
                    widget.client.canRequest &&
                    widget.client.operational)
                ? _reactivate
                : null,
            icon: _inFlight
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.verified_user_outlined,
                    size: McwSize.iconMd),
            label: Text(buttonLabel),
          ),
          const SizedBox(height: 4),
          Text(
            l['windowsWillConfirm'],
            style: c.muted,
          ),
          if (_feedback != null) ...[
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Text(
                _feedback!,
                style: c.secondary.copyWith(
                  color: _isError ? c.active : c.protected,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Manual coordinated privacy lock panel for Overview (compact) and Controls (full).
/// Always separates software mic mute from OS access denial and exposes partial outcomes.
class ManualPrivacyLockPanel extends StatefulWidget {
  const ManualPrivacyLockPanel({
    super.key,
    required this.client,
    required this.locale,
    required this.advanced,
    this.compact = false,
  });

  final ConsultationClient client;
  final String locale;
  final bool advanced;
  final bool compact;

  @override
  State<ManualPrivacyLockPanel> createState() => _ManualPrivacyLockPanelState();
}

class _ManualPrivacyLockPanelState extends State<ManualPrivacyLockPanel> {
  Map<String, dynamic>? _report;
  String? _error;
  bool _busy = false;

  Labels get l => Labels(widget.locale);

  @override
  void initState() {
    super.initState();
  }

  Future<void> _refresh() async {
    if (_busy || !widget.client.canRequest) return;
    final session = widget.client.session;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res =
          await widget.client.requestTools(const ToolsRequest.privacyLockStatus());
      if (!mounted || widget.client.session != session) return;
      final raw = res.data?['privacy_lock'];
      if (raw is Map<String, dynamic>) {
        setState(() {
          _report = Map<String, dynamic>.from(raw);
          _error = res.error;
        });
      }
    } catch (e) {
      if (mounted && widget.client.session == session) {
        setState(() => _error = '$e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(bool enable) async {
    if (_busy || !widget.client.canRequest || !widget.client.operational) return;
    final session = widget.client.session;
    final expectedGen = _report?['generation'] as int?;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final req = enable
          ? ToolsRequest.privacyLockEnable(expectedGeneration: expectedGen)
          : ToolsRequest.privacyLockDisable(expectedGeneration: expectedGen);
      final res = await widget.client.requestTools(req);
      if (!mounted || widget.client.session != session) return;
      final raw = res.data?['privacy_lock'];
      if (raw is Map<String, dynamic>) {
        setState(() {
          _report = Map<String, dynamic>.from(raw);
          _error = res.error;
        });
      }
    } catch (e) {
      if (mounted && widget.client.session == session) {
        setState(() => _error = '$e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  McwStatusTone _toneFor(String effective) => switch (effective) {
        'applied' => McwStatusTone.protected,
        'partial' || 'requested' => McwStatusTone.warning,
        'failed' => McwStatusTone.active,
        _ => McwStatusTone.unknown,
      };

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final rep = _report;
    final active = rep?['active'] == true;
    final effective = rep?['effective'] as String? ?? 'unknown';
    final canMutate = !_busy && widget.client.canRequest && widget.client.operational;
    final notes = (rep?['notes'] as List?)?.cast<String>() ?? const <String>[];

    return McwSurface(
      padding: EdgeInsets.all(widget.compact ? 14 : McwSpace.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    active ? Icons.lock_outline : Icons.lock_open_outlined,
                    size: 18,
                    color: active ? c.protectedIcon : c.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      l['manualLockTitle'],
                      style: c.cardTitle,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                  ),
                ],
              ),
              McwStatusBadge(
                label: l['lockState_$effective'],
                tone: _toneFor(effective),
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(l['manualLockDesc'], style: c.secondary),
          if (_busy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            McwNoticeBanner(text: _error!, tone: McwStatusTone.active),
          ],
          if (!widget.compact && rep != null) ...[
            const SizedBox(height: 10),
            McwKeyValueRow(
              label: l['microphone'],
              value: '${rep['microphone_mute_state']} (${l['micNotAccessDenialShort']})',
            ),
            const SizedBox(height: 4),
            McwKeyValueRow(
              label: l['camera'],
              value: '${rep['camera_state']}'
                  '${rep['camera_needs_reactivation'] == true ? ' · ${l['cameraNeedsReactivation']}' : ''}',
            ),
            if (widget.advanced) ...[
              const SizedBox(height: 4),
              McwKeyValueRow(
                label: l['manualLockGeneration'],
                value: '${rep['generation']}',
                tabular: true,
              ),
            ],
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final note in notes.take(widget.advanced ? 6 : 2))
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text('• $note', style: c.muted),
                ),
            ],
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: ValueKey(active ? 'manual_lock.disable' : 'manual_lock.enable'),
                style: mcwTonalButtonStyle(context, compact: widget.compact),
                onPressed: canMutate ? () => _toggle(!active) : null,
                icon: Icon(
                  active ? Icons.lock_open_outlined : Icons.lock_outline,
                  size: McwSize.iconMd,
                ),
                label: Text(l[active ? 'manualLockDisable' : 'manualLockEnable']),
              ),
              OutlinedButton.icon(
                style: mcwSecondaryButtonStyle(context, compact: true),
                onPressed: !_busy && widget.client.canRequest ? _refresh : null,
                icon: const Icon(Icons.refresh, size: 14),
                label: Text(l['queryRefresh']),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Favorites quick access panel.
/// When [hideWhenEmpty] is true (Overview), returns SizedBox.shrink() if there
/// are no favorites so the Overview stays uncluttered.
class FavoritesPanel extends StatefulWidget {
  const FavoritesPanel({
    super.key,
    required this.client,
    required this.locale,
    this.hideWhenEmpty = false,
  });

  final ConsultationClient client;
  final String locale;
  final bool hideWhenEmpty;

  @override
  State<FavoritesPanel> createState() => _FavoritesPanelState();
}

class _FavoritesPanelState extends State<FavoritesPanel> {
  List<Map<String, dynamic>> _favorites = const [];
  List<Map<String, dynamic>> _discovered = const [];
  String? _error;
  bool _busy = false;
  bool _loaded = false;

  Labels get l => Labels(widget.locale);

  @override
  void initState() {
    super.initState();
  }

  Future<void> _load() async {
    if (_busy || !widget.client.canRequest) return;
    final session = widget.client.session;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final favRes =
          await widget.client.requestTools(const ToolsRequest.favoritesList());
      final rulesRes = widget.hideWhenEmpty
          ? null
          : await widget.client.requestTools(const ToolsRequest.rulesStatus());
      if (!mounted || widget.client.session != session) return;
      final favRaw = (favRes.data?['favorites'] as List?) ?? const [];
      final rulesOverview = rulesRes?.data?['rules_overview'];
      final appsRaw = rulesOverview is Map<String, dynamic>
          ? (rulesOverview['apps'] as List?) ?? const []
          : const [];
      setState(() {
        _favorites = favRaw
            .whereType<Map<String, dynamic>>()
            .map(Map<String, dynamic>.from)
            .toList(growable: false);
        _discovered = appsRaw
            .whereType<Map<String, dynamic>>()
            .map(Map<String, dynamic>.from)
            .toList(growable: false);
        _loaded = true;
        _error = favRes.error;
      });
    } catch (e) {
      if (mounted && widget.client.session == session) {
        setState(() {
          _error = '$e';
          _loaded = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add(Map<String, dynamic> app) async {
    if (_busy || !widget.client.canRequest) return;
    setState(() => _busy = true);
    try {
      final res = await widget.client.requestTools(ToolsRequest.favoritesAdd(
        appId: app['id'] as String,
        displayName: app['display_name'] as String,
        kind: app['kind'] as String,
      ));
      if (!mounted) return;
      final favRaw = (res.data?['favorites'] as List?) ?? const [];
      setState(() {
        _favorites = favRaw
            .whereType<Map<String, dynamic>>()
            .map(Map<String, dynamic>.from)
            .toList(growable: false);
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(String appId) async {
    if (_busy || !widget.client.canRequest) return;
    setState(() => _busy = true);
    try {
      final res = await widget.client.requestTools(
        ToolsRequest.favoritesRemove(appId),
      );
      if (!mounted) return;
      final favRaw = (res.data?['favorites'] as List?) ?? const [];
      setState(() {
        _favorites = favRaw
            .whereType<Map<String, dynamic>>()
            .map(Map<String, dynamic>.from)
            .toList(growable: false);
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hideWhenEmpty && _favorites.isEmpty) {
      return const SizedBox.shrink();
    }
    final c = McwColors.of(context);
    final favIds = _favorites
        .map((f) => ((f['app'] as Map<String, dynamic>)['id'] as String)
            .toLowerCase())
        .toSet();
    final addable = _discovered
        .where((entry) {
          final app = entry['app'];
          if (app is! Map<String, dynamic>) return false;
          final id = (app['id'] as String?)?.toLowerCase() ?? '';
          return id.isNotEmpty && !favIds.contains(id);
        })
        .take(10)
        .toList(growable: false);

    return McwSurface(
      padding: const EdgeInsets.all(McwSpace.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.star_outline, size: 18, color: c.accent),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      l['favoritesTitle'],
                      style: c.cardTitle,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                style: mcwSecondaryButtonStyle(context, compact: true),
                onPressed: !_busy && widget.client.canRequest ? _load : null,
                icon: const Icon(Icons.refresh, size: 14),
                label: Text(l['queryRefresh']),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(l['favoritesNote'], style: c.muted),
          if (_busy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            McwNoticeBanner(text: _error!, tone: McwStatusTone.active),
          ],
          const SizedBox(height: 10),
          if (_favorites.isEmpty && _loaded)
            Text(l['favoritesEmpty'], style: c.secondary)
          else
            for (var i = 0; i < _favorites.length; i++) ...[
              if (i > 0) Divider(color: c.borderSubtle, height: 1),
              Builder(builder: (_) {
                final fav = _favorites[i];
                final app = fav['app'] as Map<String, dynamic>;
                final avail = fav['availability'] as String? ?? 'unidentifiable';
                final controllable = fav['controllable'] == true;
                final availTone = switch (avail) {
                  'available' =>
                    controllable ? McwStatusTone.protected : McwStatusTone.info,
                  'unavailable_or_uninstalled' => McwStatusTone.warning,
                  _ => McwStatusTone.unknown,
                };
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(app['display_name'] as String,
                              style: c.bodyStrong),
                          Text(
                            l['favAvail_$avail'],
                            style: c.muted,
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          McwStatusBadge(
                            label: l[controllable
                                ? 'favControllable'
                                : 'favReadOnly'],
                            tone: availTone,
                            compact: true,
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: l['favoritesRemove'],
                            onPressed: !_busy
                                ? () => _remove(app['id'] as String)
                                : null,
                            icon: const Icon(Icons.star, size: 18),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],
          if (!widget.hideWhenEmpty && addable.isNotEmpty) ...[
            const Divider(height: 20),
            Text(l['favoritesAddSection'], style: c.sectionLabel),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in addable)
                  ActionChip(
                    avatar: const Icon(Icons.star_border, size: 15),
                    label: Text((entry['app'] as Map<String, dynamic>)['display_name']
                        as String),
                    onPressed: !_busy
                        ? () => _add(entry['app'] as Map<String, dynamic>)
                        : null,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Per-application notification & sound overrides + native shortcuts settings.
class AppAlertsAndShortcutsPanel extends StatefulWidget {
  const AppAlertsAndShortcutsPanel({
    super.key,
    required this.client,
    required this.locale,
  });

  final ConsultationClient client;
  final String locale;

  @override
  State<AppAlertsAndShortcutsPanel> createState() =>
      _AppAlertsAndShortcutsPanelState();
}

class _AppAlertsAndShortcutsPanelState
    extends State<AppAlertsAndShortcutsPanel> {
  List<Map<String, dynamic>> _alerts = const [];
  Map<String, dynamic>? _capability;
  final _openCtrl = TextEditingController();
  final _lockCtrl = TextEditingController();
  final _quickCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _savedMessage;

  Labels get l => Labels(widget.locale);

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _openCtrl.dispose();
    _lockCtrl.dispose();
    _quickCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy || !widget.client.canRequest) return;
    setState(() {
      _busy = true;
      _error = null;
      _savedMessage = null;
    });
    try {
      final alertsRes =
          await widget.client.requestTools(const ToolsRequest.appAlertsList());
      final scRes =
          await widget.client.requestTools(const ToolsRequest.shortcutsGet());
      if (!mounted) return;
      final rawAlerts = (alertsRes.data?['app_alerts'] as List?) ?? const [];
      final sc = scRes.data?['shortcuts'] as Map<String, dynamic>?;
      final cap = scRes.data?['capability'] as Map<String, dynamic>?;
      setState(() {
        _alerts = rawAlerts
            .whereType<Map<String, dynamic>>()
            .map(Map<String, dynamic>.from)
            .toList(growable: false);
        _capability = cap == null ? null : Map<String, dynamic>.from(cap);
        _openCtrl.text = sc?['open_app'] as String? ?? '';
        _lockCtrl.text = sc?['manual_lock'] as String? ?? '';
        _quickCtrl.text = sc?['quick_controls'] as String? ?? '';
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveShortcuts() async {
    if (_busy || !widget.client.canRequest) return;
    setState(() {
      _busy = true;
      _error = null;
      _savedMessage = null;
    });
    try {
      String? norm(TextEditingController c) =>
          c.text.trim().isEmpty ? null : c.text.trim();
      final res = await widget.client.requestTools(ToolsRequest.shortcutsSet(
        openApp: norm(_openCtrl),
        manualLock: norm(_lockCtrl),
        quickControls: norm(_quickCtrl),
      ));
      if (!mounted) return;
      if (res.error != null) {
        setState(() => _error = res.error);
      } else {
        setState(() => _savedMessage = l['shortcutsSaved']);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetAlert(String appId) async {
    if (_busy || !widget.client.canRequest) return;
    setState(() => _busy = true);
    try {
      final res = await widget.client
          .requestTools(ToolsRequest.appAlertsReset(appId));
      if (!mounted) return;
      final rawAlerts = (res.data?['app_alerts'] as List?) ?? const [];
      setState(() {
        _alerts = rawAlerts
            .whereType<Map<String, dynamic>>()
            .map(Map<String, dynamic>.from)
            .toList(growable: false);
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final supported = _capability?['global_shortcuts_supported'] == true;
    final limitation = _capability?['limitation'] as String?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        McwSurface(
          padding: const EdgeInsets.all(McwSpace.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 6,
                children: [
                  Text(l['appAlertsTitle'], style: c.cardTitle),
                  OutlinedButton.icon(
                    key: const ValueKey('settings.m2.refresh'),
                    style: mcwSecondaryButtonStyle(context, compact: true),
                    onPressed: !_busy && widget.client.canRequest ? _load : null,
                    icon: const Icon(Icons.refresh, size: 14),
                    label: Text(l['queryRefresh']),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(l['appAlertsNote'], style: c.muted),
              const SizedBox(height: 10),
              if (_alerts.isEmpty)
                Text(l['appAlertsEmpty'], style: c.secondary)
              else
                for (var i = 0; i < _alerts.length; i++) ...[
                  if (i > 0) Divider(color: c.borderSubtle, height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_alerts[i]['display_name'] as String,
                                style: c.bodyStrong),
                            Text(_alerts[i]['app_id'] as String,
                                style: c.muted),
                          ],
                        ),
                        OutlinedButton(
                          style: mcwSecondaryButtonStyle(context, compact: true),
                          onPressed: !_busy
                              ? () => _resetAlert(_alerts[i]['app_id'] as String)
                              : null,
                          child: Text(l['appAlertsRestoreGlobal']),
                        ),
                      ],
                    ),
                  ),
                ],
            ],
          ),
        ),
        const SizedBox(height: McwSpace.cardGap),
        McwSurface(
          padding: const EdgeInsets.all(McwSpace.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(l['shortcutsTitle'], style: c.cardTitle),
                  McwStatusBadge(
                    label: l[supported
                        ? 'shortcutsSupported'
                        : 'shortcutsUnavailable'],
                    tone: supported
                        ? McwStatusTone.protected
                        : McwStatusTone.warning,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                limitation ?? l['shortcutsDisabledByDefault'],
                style: c.muted,
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                McwNoticeBanner(text: _error!, tone: McwStatusTone.active),
              ],
              if (_savedMessage != null) ...[
                const SizedBox(height: 8),
                McwNoticeBanner(
                    text: _savedMessage!, tone: McwStatusTone.protected),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _openCtrl,
                enabled: supported && !_busy,
                decoration: InputDecoration(
                  labelText: l['shortcutOpenApp'],
                  hintText: 'Ctrl+Alt+M',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _lockCtrl,
                enabled: supported && !_busy,
                decoration: InputDecoration(
                  labelText: l['shortcutManualLock'],
                  hintText: 'Ctrl+Alt+L',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _quickCtrl,
                enabled: supported && !_busy,
                decoration: InputDecoration(
                  labelText: l['shortcutQuickControls'],
                  hintText: 'Ctrl+Alt+K',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.tonal(
                style: mcwTonalButtonStyle(context, compact: true),
                onPressed: supported && !_busy ? _saveShortcuts : null,
                child: Text(l['shortcutsSave']),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
