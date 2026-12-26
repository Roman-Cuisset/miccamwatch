import 'package:flutter/material.dart';

import 'app_names.dart';
import 'consultation.dart';
import 'labels.dart';
import 'rules_model.dart';
import 'theme/design_tokens.dart';
import 'theme/mcw_components.dart';
import 'theme/mcw_theme.dart';
import 'tools_model.dart';

/// M2 Octelyo-grade panel for per-application microphone & camera privacy rules.
/// Only exposes real native controls reported by Rust; never fakes Win32 blocks.
class PerAppRulesPanel extends StatefulWidget {
  const PerAppRulesPanel({
    super.key,
    required this.client,
    required this.locale,
    this.advanced = false,
  });

  final ConsultationClient client;
  final String locale;
  final bool advanced;

  @override
  State<PerAppRulesPanel> createState() => _PerAppRulesPanelState();
}

class _PerAppRulesPanelState extends State<PerAppRulesPanel> {
  RulesOverviewData? _overview;
  String? _loadedSession;
  String? _issue;
  bool _busy = false;
  String _search = '';
  String _filterResource = 'all';
  bool _controllableOnly = true;
  bool _showAppsList = false;

  ConsultationClient get client => widget.client;
  Labels get l => Labels(widget.locale);

  @override
  void initState() {
    super.initState();
    _showAppsList = widget.advanced;
    client.addListener(_maybeAutoLoad);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoLoad());
  }

  @override
  void didUpdateWidget(covariant PerAppRulesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      oldWidget.client.removeListener(_maybeAutoLoad);
      widget.client.addListener(_maybeAutoLoad);
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoLoad());
    } else if (_loadedSession != widget.client.session && !_busy && widget.client.canRequest) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoLoad());
    }
  }

  @override
  void dispose() {
    client.removeListener(_maybeAutoLoad);
    super.dispose();
  }

  void _maybeAutoLoad() {
    if (!mounted || _busy || !client.canRequest) return;
    if (_loadedSession != client.session) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    if (_busy || !client.canRequest) return;
    final session = client.session;
    setState(() {
      _busy = true;
      _issue = null;
    });
    try {
      final report = await client.requestTools(const ToolsRequest.rulesStatus());
      if (!mounted || client.session != session) return;
      final raw = report.data?['rules_overview'];
      if (raw is Map<String, dynamic>) {
        setState(() {
          _overview = RulesOverviewData.fromJson(raw);
          _loadedSession = session;
          _issue = report.error;
        });
      }
    } catch (error) {
      if (mounted && client.session == session) {
        setState(() => _issue = '$error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmBlock(DiscoveredRuleApp target) async {
    final c = McwColors.of(context);
    var selectedResource = 'both';
    int? selectedDuration;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          constraints: const BoxConstraints(maxWidth: 460),
          title: Text('${l['rulesBlockTitle']} · ${target.app.displayName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l['rulesBlockWarning'], style: c.secondary),
              const SizedBox(height: McwSpace.md),
              Text(l['historyColResource'], style: c.sectionLabel),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in const ['microphone', 'camera', 'both'])
                    ChoiceChip(
                      label: Text(l[r == 'both' ? 'rulesBothResources' : r]),
                      selected: selectedResource == r,
                      onSelected: (_) => setDialogState(() => selectedResource = r),
                    ),
                ],
              ),
              const SizedBox(height: McwSpace.md),
              Text(l['rulesDurationLabel'], style: c.sectionLabel),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final opt in const <(int?, String)>[
                    (null, 'rulesPersistent'),
                    (15, '15 min'),
                    (60, '1 h'),
                    (240, '4 h'),
                    (1440, '24 h'),
                  ])
                    ChoiceChip(
                      label: Text(opt.$1 == null ? l[opt.$2] : opt.$2),
                      selected: selectedDuration == opt.$1,
                      onSelected: (_) => setDialogState(() => selectedDuration = opt.$1),
                    ),
                ],
              ),
              if (widget.advanced) ...[
                const SizedBox(height: McwSpace.md),
                Text(target.app.id, style: c.numeric.copyWith(fontSize: 11, color: c.textMuted)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l['autostartCancel']),
            ),
            FilledButton(
              style: mcwPrimaryButtonStyle(context),
              onPressed: () => Navigator.pop(context, true),
              child: Text(l['rulesBlockAction']),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted || !client.canRequest || !client.operational) return;
    final session = client.session;
    setState(() {
      _busy = true;
      _issue = null;
    });
    try {
      final report = await client.requestTools(
        ToolsRequest.rulesBlock(
          target.app.id,
          selectedResource,
          durationMinutes: selectedDuration,
        ),
      );
      if (!mounted || client.session != session) return;
      final raw = report.data?['rules_overview'];
      setState(() {
        if (raw is Map<String, dynamic>) {
          _overview = RulesOverviewData.fromJson(raw);
          _loadedSession = session;
        }
        _issue = report.error;
      });
    } catch (error) {
      if (mounted && client.session == session) setState(() => _issue = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRemove(AppPrivacyRule rule) async {
    final c = McwColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 440),
        title: Text('${l['rulesRemoveTitle']} · ${rule.app.displayName}'),
        content: Text(
          rule.ownsAnyWrite ? l['rulesRemoveOwnedScope'] : l['rulesRemoveUnownedScope'],
          style: c.secondary,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l['autostartCancel']),
          ),
          FilledButton(
            style: mcwPrimaryButtonStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l['rulesRemoveAction']),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || !client.canRequest || !client.operational) return;
    final session = client.session;
    setState(() {
      _busy = true;
      _issue = null;
    });
    try {
      final report = await client.requestTools(ToolsRequest.rulesRemove(rule.id));
      if (!mounted || client.session != session) return;
      final raw = report.data?['rules_overview'];
      setState(() {
        if (raw is Map<String, dynamic>) {
          _overview = RulesOverviewData.fromJson(raw);
          _loadedSession = session;
        }
        _issue = report.error;
      });
    } catch (error) {
      if (mounted && client.session == session) setState(() => _issue = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  McwStatusTone _effectiveTone(String state) => switch (state) {
    'applied' => McwStatusTone.protected,
    'partial' || 'pending' || 'global_blocked' || 'already_denied' => McwStatusTone.warning,
    'failed' => McwStatusTone.active,
    _ => McwStatusTone.unknown,
  };

  String _effectiveLabel(String state) => switch (state) {
    'applied' => l['rulesStateApplied'],
    'partial' => l['rulesStatePartial'],
    'pending' => l['rulesStatePending'],
    'unavailable' => l['rulesStateUnavailable'],
    'already_denied' => l['rulesStateAlreadyDenied'],
    'global_blocked' => l['rulesStateGlobalBlocked'],
    'failed' => l['rulesStateFailed'],
    'expired' => l['rulesStateExpired'],
    _ => l['unknown'],
  };

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return AnimatedBuilder(
      animation: client,
      builder: (context, _) {
        final data = _overview;
        final caps = data?.capabilities;
        final stale = _loadedSession != null && _loadedSession != client.session;
        final query = _search.trim().toLowerCase();
        final rules = (data?.rules ?? const <AppPrivacyRule>[])
            .where((r) =>
                (_filterResource == 'all' || r.resource == _filterResource || r.resource == 'both') &&
                (query.isEmpty ||
                    r.app.displayName.toLowerCase().contains(query) ||
                    r.app.id.toLowerCase().contains(query)))
            .toList(growable: false);
        final allApps = data?.apps ?? const <DiscoveredRuleApp>[];
        final compatibleCount = allApps.where((a) => a.controllable).length;
        final infoCount = allApps.length - compatibleCount;
        final apps = allApps
            .where((a) =>
                (!_controllableOnly || a.controllable) &&
                (query.isEmpty ||
                    a.app.displayName.toLowerCase().contains(query) ||
                    a.app.id.toLowerCase().contains(query)))
            .toList(growable: false);

        final canMutate = !_busy && client.canRequest && client.operational && !stale;

        return McwSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: McwSpace.md,
                runSpacing: McwSpace.sm,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l['rulesTitle'], style: c.cardTitle),
                      const SizedBox(height: 2),
                      Text(l['rulesSubtitle'], style: c.muted),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (!widget.advanced && (caps?.packagedPerAppSupported ?? false))
                        OutlinedButton.icon(
                          key: const ValueKey('rules.toggleApps'),
                          style: mcwTonalButtonStyle(context),
                          onPressed: () => setState(() => _showAppsList = !_showAppsList),
                          icon: Icon(
                            _showAppsList ? Icons.expand_less : Icons.add_moderator_outlined,
                            size: McwSize.iconMd,
                          ),
                          label: Text(l[_showAppsList ? 'rulesHideApps' : 'rulesManageApps']),
                        ),
                      OutlinedButton.icon(
                        key: const ValueKey('rules.refresh'),
                        style: mcwSecondaryButtonStyle(context),
                        onPressed: !_busy && client.canRequest ? _refresh : null,
                        icon: const Icon(Icons.refresh, size: McwSize.iconMd),
                        label: Text(l['queryRefresh']),
                      ),
                    ],
                  ),
                ],
              ),
              if (_busy) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
              if (caps != null && !caps.packagedPerAppSupported) ...[
                const SizedBox(height: McwSpace.sm + 2),
                McwNoticeBanner(
                  text: l['rulesPlatformUnavailable'],
                  tone: McwStatusTone.unknown,
                  icon: Icons.info_outline,
                ),
              ],
              if (caps != null && caps.packagedPerAppSupported && !caps.unpackagedPerAppSupported) ...[
                const SizedBox(height: McwSpace.sm + 2),
                McwNoticeBanner(
                  text: l['rulesWin32LimitNote'],
                  tone: McwStatusTone.info,
                  icon: Icons.info_outline,
                ),
              ],
              if (caps != null && caps.cameraGlobalState?.toLowerCase() == 'deny') ...[
                const SizedBox(height: 8),
                McwNoticeBanner(
                  text: l['rulesGlobalCamDeny'],
                  tone: McwStatusTone.warning,
                ),
              ],
              if (caps != null && caps.microphoneGlobalState?.toLowerCase() == 'deny') ...[
                const SizedBox(height: 8),
                McwNoticeBanner(
                  text: l['rulesGlobalMicDeny'],
                  tone: McwStatusTone.warning,
                ),
              ],
              if (_issue != null) ...[
                const SizedBox(height: 8),
                McwNoticeBanner(text: _issue!, tone: McwStatusTone.active),
              ],
              const SizedBox(height: McwSpace.md),
              if (widget.advanced || ((data?.apps.length ?? 0) >= 4 && _showAppsList)) ...[
                LayoutBuilder(
                  builder: (context, constraints) {
                    final search = TextField(
                      key: const ValueKey('rules.search'),
                      style: c.body,
                      decoration: InputDecoration(
                        hintText: l['rulesSearchHint'],
                        prefixIcon: const Icon(Icons.search, size: McwSize.iconMd),
                        prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                      ),
                      onChanged: (v) => setState(() => _search = v),
                    );
                    final filters = Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final r in const ['all', 'microphone', 'camera'])
                          ChoiceChip(
                            label: Text(l[r == 'all' ? 'viewAllResources' : r]),
                            selected: _filterResource == r,
                            onSelected: (_) => setState(() => _filterResource = r),
                          ),
                      ],
                    );
                    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                    if (constraints.maxWidth < 820 || textScale > 1.3) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [search, const SizedBox(height: 8), filters],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: search),
                        const SizedBox(width: McwSpace.md),
                        Flexible(child: filters),
                      ],
                    );
                  },
                ),
                const SizedBox(height: McwSpace.md),
              ],
              if (data == null && !_busy)
                McwEmptyState(
                  icon: Icons.shield_outlined,
                  message: l['rulesNotLoaded'],
                )
              else if (rules.isEmpty)
                McwEmptyState(
                  icon: Icons.verified_user_outlined,
                  message: l['rulesEmptyTitle'],
                  detail: l['rulesEmptyDetail'],
                )
              else
                LayoutBuilder(
                  builder: (context, listConstraints) {
                    final compactRow = listConstraints.maxWidth < 460 ||
                        MediaQuery.textScalerOf(context).scale(1.0) > 1.3;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < rules.length; i++) ...[
                          if (i > 0) Divider(color: c.borderSubtle, height: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Builder(
                              builder: (context) {
                                final displayLabel = friendlyAppName(
                                  rules[i].app.displayName,
                                  unattributedFallback: l['unidentifiedApp'],
                                );
                                final info = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(displayLabel, style: c.bodyStrong),
                                        McwStatusBadge(
                                          label: _effectiveLabel(rules[i].effective),
                                          tone: _effectiveTone(rules[i].effective),
                                          compact: true,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${l[rules[i].resource == 'both' ? 'rulesBothResources' : rules[i].resource]}'
                                      '${rules[i].expiresAt != null ? ' · ${formatLocalDateTime(context, rules[i].expiresAt!)}' : ' · ${l['rulesPersistent']}'}',
                                      style: c.muted,
                                    ),
                                    if (widget.advanced && rules[i].detail != null) ...[
                                      const SizedBox(height: 2),
                                      Text(rules[i].detail!, style: c.caption),
                                    ],
                                  ],
                                );
                                final actionBtn = OutlinedButton(
                                  key: ValueKey('rules.remove.${rules[i].id}'),
                                  style: mcwSecondaryButtonStyle(context, danger: rules[i].ownsAnyWrite, compact: true),
                                  onPressed: canMutate ? () => _confirmRemove(rules[i]) : null,
                                  child: Text(l['rulesRemoveShort']),
                                );
                                if (compactRow) {
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [info, const SizedBox(height: 8), actionBtn],
                                  );
                                }
                                return Row(
                                  children: [
                                    Expanded(child: info),
                                    const SizedBox(width: 8),
                                    actionBtn,
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              if (_showAppsList && caps != null && caps.packagedPerAppSupported) ...[
                const SizedBox(height: McwSpace.md),
                Divider(color: c.borderSubtle, height: 1),
                const SizedBox(height: McwSpace.md),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(l['rulesPackagedAppsTitle'], style: c.sectionLabel),
                        McwStatusBadge(
                          label: '$compatibleCount ${l['rulesCountCompatible']}'
                              '${infoCount > 0 ? ' · $infoCount ${l['rulesCountInfo']}' : ''}',
                          tone: McwStatusTone.unknown,
                          compact: true,
                        ),
                      ],
                    ),
                    if (infoCount > 0)
                      FilterChip(
                        key: const ValueKey('rules.compatibleOnly'),
                        label: Text(l['rulesCompatibleOnly']),
                        selected: _controllableOnly,
                        onSelected: (v) => setState(() => _controllableOnly = v),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (apps.isEmpty)
                  Text(l['rulesNoPackagedApps'], style: c.muted)
                else
                  LayoutBuilder(
                    builder: (context, listConstraints) {
                      final compactRow = listConstraints.maxWidth < 460 ||
                          MediaQuery.textScalerOf(context).scale(1.0) > 1.3;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < apps.length; i++) ...[
                            if (i > 0) Divider(color: c.borderSubtle, height: 1),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Builder(
                                builder: (context) {
                                  final app = apps[i];
                                  final displayLabel = friendlyAppName(
                                    app.app.displayName,
                                    unattributedFallback: l['unidentifiedApp'],
                                  );
                                  final micLabel = translateConsentValue(app.microphoneConsent, (k) => l[k]);
                                  final camLabel = translateConsentValue(app.cameraConsent, (k) => l[k]);
                                  final info = Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(displayLabel, style: c.body.copyWith(fontWeight: FontWeight.w500)),
                                      const SizedBox(height: 2),
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 2,
                                        children: [
                                          Text(
                                            '${l['microphone']}: $micLabel',
                                            style: c.muted.copyWith(
                                              color: app.microphoneConsent?.toLowerCase() == 'deny' ? c.active : c.textMuted,
                                            ),
                                          ),
                                          Text(
                                            '${l['camera']}: $camLabel',
                                            style: c.muted.copyWith(
                                              color: app.cameraConsent?.toLowerCase() == 'deny' ? c.active : c.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (widget.advanced)
                                        Text(
                                          app.app.id,
                                          style: c.numeric.copyWith(fontSize: 10.5, color: c.textMuted),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                    ],
                                  );
                                  final actionBtn = app.controllable
                                      ? OutlinedButton.icon(
                                          key: ValueKey('rules.block.${app.app.id}'),
                                          style: mcwTonalButtonStyle(context, compact: true),
                                          onPressed: canMutate ? () => _confirmBlock(app) : null,
                                          icon: const Icon(Icons.block_outlined, size: 14),
                                          label: Text(l['rulesBlockShort']),
                                        )
                                      : McwStatusBadge(
                                          label: l['rulesNotControllable'],
                                          tone: McwStatusTone.unknown,
                                          compact: true,
                                        );
                                  if (compactRow) {
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [info, const SizedBox(height: 8), actionBtn],
                                    );
                                  }
                                  return Row(
                                    children: [
                                      Expanded(child: info),
                                      const SizedBox(width: 8),
                                      actionBtn,
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}
