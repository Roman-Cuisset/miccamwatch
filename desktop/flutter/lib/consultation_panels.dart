import 'dart:io';

import 'package:flutter/material.dart';

import 'consultation.dart';
import 'consultation_model.dart';
import 'labels.dart';
import 'tools_panels.dart';
import 'theme/design_tokens.dart';
import 'theme/mcw_components.dart';
import 'theme/mcw_theme.dart';

class HistoryPanel extends StatefulWidget {
  const HistoryPanel({super.key, required this.client, required this.locale, this.advanced = true});
  final ConsultationClient client;
  final String locale;
  final bool advanced;

  @override
  State<HistoryPanel> createState() => _HistoryPanelState();
}

class _HistoryPanelState extends State<HistoryPanel> {
  String search = '';
  String resource = 'all';
  bool confirmedOnly = false;
  ConsultationClient get client => widget.client;
  String get locale => widget.locale;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: client,
    builder: (context, _) {
      final l = Labels(locale);
      final c = McwColors.of(context);
      final query = search.trim().toLowerCase();
      final advanced = widget.advanced;
      final entries = client.entries.where((entry) =>
        (resource == 'all' || entry.resource == resource) &&
        (!confirmedOnly || entry.activity == 'active') &&
        (query.isEmpty || (entry.application ?? '').toLowerCase().contains(query) ||
          (advanced && (entry.pid?.toString() ?? '').contains(query)))).toList(growable: false);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Card(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l[advanced ? 'historyScope' : 'historyLocalTime'], style: c.body),
                  if (advanced) ...[
                    const SizedBox(height: 2),
                    Text(l['historyOrdering'], style: c.secondary),
                  ],
                  const SizedBox(height: McwSpace.sm),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    Semantics(identifier: 'history.refresh', enabled: client.canRequest,
                      child: OutlinedButton.icon(
                      key: const ValueKey('history.refresh'),
                      style: mcwCompactButtonStyle(context),
                      onPressed: client.canRequest
                          ? () => client.refreshHistory()
                          : null,
                      icon: const Icon(Icons.refresh, size: McwSize.iconSm),
                      label: Text(l['queryRefresh']),
                    )),
                    Semantics(identifier: 'history.clear', enabled: client.canRequest, child: TextButton.icon(
                      key: const ValueKey('history.clear'),
                      style: mcwCompactButtonStyle(context, danger: true),
                      onPressed: client.canRequest ? () => clearRecordedHistory(context, client, l) : null,
                      icon: const Icon(Icons.delete_outline, size: McwSize.iconSm),
                      label: Text(l['clearHistory']))),
                  ]),
                ],
              ),
              _Availability(client: client, labels: l),
              _Status(status: client.historyStatus, labels: l, name: 'history'),
            ],
          ),
          if (client.historyStale)
            _Warning(
              key: const ValueKey('history.stale'),
              text: l['historyPrevious'],
            ),
          if (client.historyIncomplete) _Warning(text: l['historyPartial']),
          if (advanced) for (final issue in client.historyIssues) _Warning(text: issue),
          if (!client.historyLoaded && !client.historyStatus.busy)
            Padding(
              padding: const EdgeInsets.only(top: McwSpace.cardGap),
              child: McwSurface(
                child: McwEmptyState(
                  icon: Icons.history_outlined,
                  message: l['historyNotLoaded'],
                ),
              ),
            ),
          if (client.historyLoaded) ...[
            const SizedBox(height: McwSpace.cardGap),
            TextField(
              key: const ValueKey('history.search'),
              style: c.body,
              decoration: InputDecoration(
                hintText: l[advanced ? 'historySearch' : 'historySearchApp'],
                prefixIcon: const Icon(Icons.search, size: McwSize.iconMd),
                prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 32),
              ),
              onChanged: (value) => setState(() => search = value),
            ),
            const SizedBox(height: McwSpace.sm),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final value in ['all', 'microphone', 'camera'])
                      ChoiceChip(
                        label: Text(l[value == 'all' ? 'viewAllResources' : value]),
                        selected: resource == value,
                        onSelected: (_) => setState(() => resource = value),
                      ),
                    FilterChip(
                      label: Text(l['active']),
                      selected: confirmedOnly,
                      onSelected: (value) => setState(() => confirmedOnly = value),
                    ),
                  ],
                ),
                Text(
                  '${l['historyLoaded']}: ${entries.length} / ${client.entries.length}',
                  style: c.numeric,
                ),
              ],
            ),
            const SizedBox(height: McwSpace.sm),
            if (entries.isEmpty)
              McwSurface(
                key: const ValueKey('history.empty'),
                child: McwEmptyState(
                  icon: Icons.filter_list_off_outlined,
                  message: l[client.entries.isEmpty ? 'historyEmpty' : 'viewNoMatchingRows'],
                ),
              )
            else
              McwSurface(
                padding: const EdgeInsets.symmetric(horizontal: McwSpace.panelPadding, vertical: 2),
                child: Column(
                  key: const ValueKey('history.records'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < entries.length; i++) ...[
                      if (i > 0) Divider(color: c.borderSubtle, height: 1),
                      _HistoryRecord(
                        key: ValueKey('history.entry.$i'),
                        entry: entries[i],
                        labels: l,
                        advanced: advanced,
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: McwSpace.sm),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('history.more'),
                  style: mcwCompactButtonStyle(context),
                  onPressed: client.canLoadMore
                      ? () => client.loadMore()
                      : null,
                  icon: const Icon(Icons.expand_more, size: McwSize.iconSm),
                  label: Text(l['historyMore']),
                ),
                if (!client.historyStale &&
                    client.nextCursor == null &&
                    client.historyStatus.state == QueryState.succeeded)
                  Text(l['historyEnd'], style: c.caption),
              ],
            ),
          ],
        ],
      );
    },
  );
}

class _HistoryRecord extends StatelessWidget {
  const _HistoryRecord({super.key, required this.entry, required this.labels, required this.advanced});
  final HistoryEntry entry;
  final Labels labels;
  final bool advanced;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final material = MaterialLocalizations.of(context);
    final localTime = DateTime.parse(entry.observedAt).toLocal();
    final date = material.formatCompactDate(localTime);
    final time = material.formatTimeOfDay(TimeOfDay.fromDateTime(localTime),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
    final action = switch (entry.activity) {
      'active' when const ['start', 'update', 'stop'].contains(entry.action) => labels[entry.action],
      'active' => labels['active'],
      'ready' => labels['readyUnconfirmed'],
      _ => labels['unknown'],
    };
    final application = entry.application;
    final showApplication = application != null &&
        !RegExp(r'[/\\]|\.(exe|bin|app)$', caseSensitive: false).hasMatch(application);
    final isActive = entry.activity == 'active';
    final isStop = entry.action == 'stop';
    final tone = isStop
        ? McwStatusTone.unknown
        : isActive
            ? McwStatusTone.active
            : entry.activity == 'ready'
                ? McwStatusTone.warning
                : McwStatusTone.unknown;
    final (_, iconColor, bg, border) = c.toneColors(tone);
    final details = Wrap(
      spacing: 14,
      runSpacing: 3,
      children: [
        if (application != null && !showApplication) SelectableText(application, style: c.caption),
        SelectableText(entry.observedAt, style: c.numeric.copyWith(fontSize: 11, color: c.textMuted)),
        Text('${labels['historyActivity']}: ${labels[entry.activity]}', style: c.caption),
        Text('${labels['confidence']}: ${labels[entry.confidence]}', style: c.caption),
        Text('${labels['historyPid']}: ${entry.pid ?? labels['unknown']}', style: c.numeric.copyWith(fontSize: 11, color: c.textMuted)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24,
                height: 24,
                margin: const EdgeInsets.only(top: 1),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: McwRadius.badgeBorder,
                  border: Border.all(color: border),
                ),
                child: Icon(
                  entry.resource == 'microphone'
                      ? Icons.mic_none
                      : entry.resource == 'camera'
                          ? Icons.videocam_outlined
                          : Icons.event_note_outlined,
                  size: 14,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (showApplication)
                          Text(application, style: c.body.copyWith(fontWeight: FontWeight.w600)),
                        SelectableText(
                          '${labels[entry.resource]} · $action',
                          style: showApplication ? c.secondary : c.bodyStrong,
                        ),
                      ],
                    ),
                    if (advanced) ...[
                      const SizedBox(height: 3),
                      details,
                    ],
                  ],
                ),
              ),
              const SizedBox(width: McwSpace.sm),
              Text(
                '$date · $time',
                style: c.numeric.copyWith(fontSize: 11.5),
              ),
            ],
          ),
          if (!advanced)
            Padding(
              padding: const EdgeInsets.only(left: 33),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(labels['details'], style: c.caption),
                children: [Align(alignment: Alignment.centerLeft, child: details)],
              ),
            ),
        ],
      ),
    );
  }
}

class DetailedDiagnosticsPanel extends StatelessWidget {
  const DetailedDiagnosticsPanel({
    super.key,
    required this.client,
    required this.locale,
  });
  final ConsultationClient client;
  final String locale;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: client,
    builder: (context, _) {
      final l = Labels(locale);
      final report = client.report;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Card(
            children: [
              Text(l['reportTitle'], style: McwColors.of(context).cardTitle),
              const SizedBox(height: 4),
              Text(l['reportScope'], style: McwColors.of(context).secondary),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Semantics(identifier: 'diagnostics.run', enabled: client.canRequest,
                    child: OutlinedButton.icon(
                    key: const ValueKey('diagnostics.run'),
                    style: mcwTonalButtonStyle(context),
                    onPressed: client.canRequest
                        ? () => client.refreshDiagnostics()
                        : null,
                    icon: const Icon(Icons.fact_check_outlined, size: McwSize.iconSm),
                    label: Text(l[report == null ? 'reportRun' : 'queryRefresh']),
                  )),
                  OutlinedButton.icon(
                    key: const ValueKey('diagnostics.copy'),
                    style: mcwCompactButtonStyle(context),
                    onPressed: report != null ? () => copyNativeDiagnostics(context, client, l) : null,
                    icon: const Icon(Icons.copy_outlined, size: McwSize.iconSm),
                    label: Text(l['copyDiagnostics'])),
                ],
              ),
              _Availability(client: client, labels: l),
              _Status(
                status: client.diagnosticsStatus,
                labels: l,
                name: 'diagnostics',
              ),
            ],
          ),
          if (client.diagnosticsStale)
            _Warning(
              key: const ValueKey('diagnostics.stale'),
              text: l['reportPrevious'],
            ),
          if (report != null) ...[
            const SizedBox(height: 10),
            _Card(
              key: const ValueKey('diagnostics.report'),
              children: [
                Wrap(
                  spacing: 18,
                  runSpacing: 5,
                  children: [
                    SelectableText(
                      '${l['reportVersion']}: ${report.engineVersion}',
                    ),
                    SelectableText(
                      '${l['reportPlatform']}: ${report.platform}',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SelectableText(
                  '${l['observedAt']}: ${report.observedAt}',
                  style: McwColors.of(context).numeric,
                ),
                if (report.incomplete) _Warning(text: l['reportIncomplete']),
                if (report.checks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(l['reportNoChecks'], style: McwColors.of(context).secondary),
                  ),
                for (final check in report.checks)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              switch (check.status) {
                                DiagnosticStatus.ok =>
                                  Icons.check_circle_outline,
                                DiagnosticStatus.warning =>
                                  Icons.warning_amber_outlined,
                                DiagnosticStatus.error => Icons.error_outline,
                                DiagnosticStatus.unknown => Icons.help_outline,
                              },
                              size: 16,
                              color: switch (check.status) {
                                DiagnosticStatus.ok => McwColors.of(context).protectedIcon,
                                DiagnosticStatus.warning => McwColors.of(context).warningIcon,
                                DiagnosticStatus.error => McwColors.of(context).activeIcon,
                                DiagnosticStatus.unknown => McwColors.of(context).unknownIcon,
                              },
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: SelectableText(
                                '${l[check.name]} · ${l['check${check.status.name}']}',
                                style: McwColors.of(context).bodyStrong,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        if (check.name == 'notification_authorization') ...[
                          SelectableText(l[switch (check.detail.split(';').first.trim()) {
                            'macos_authorization=not_determined' => 'macosNotificationsNotDetermined',
                            'macos_authorization=denied' => 'macosNotificationsDenied',
                            'macos_authorization=authorized' => 'macosNotificationsAuthorized',
                            'macos_authorization=authorized_without_alerts' => 'macosNotificationsNoAlerts',
                            'macos_authorization=provisional' => 'macosNotificationsProvisional',
                            _ => 'macosNotificationsUnknown',
                          }]),
                          SelectableText(l['macosBannerUnverified']),
                          if (Platform.isMacOS && !client.diagnosticsStale &&
                              (check.detail.contains('macos_authorization=denied') ||
                               check.detail.contains('macos_authorization=authorized_without_alerts')))
                            OutlinedButton.icon(icon: const Icon(Icons.settings_outlined),
                              onPressed: () => _openNotificationSettings(context, l),
                              label: Text(l['openNotificationSettings'])),
                        ],
                        SelectableText(check.detail),
                        if (check.remedy != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: SelectableText(
                              '${l['reportRemedy']}: ${check.remedy}',
                            ),
                          ),
                      ],
                    ),
                  ),
                if (report.limitations.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    l['reportLimitations'],
                    style: McwColors.of(context).bodyStrong,
                  ),
                  for (final limitation in report.limitations)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: SelectableText(limitation, style: McwColors.of(context).secondary),
                    ),
                ],
              ],
            ),
          ],
        ],
      );
    },
  );
}

Future<void> _openNotificationSettings(BuildContext context, Labels labels) async {
  const modern = '/System/Applications/System Settings.app';
  const legacy = '/System/Applications/System Preferences.app';
  final application = await Directory(modern).exists() ? modern : legacy;
  try {
    await Process.start('/usr/bin/open', [application], mode: ProcessStartMode.detached);
  } on ProcessException {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(labels['macosNotificationsDenied'])));
  }
}

class AutostartPanel extends StatefulWidget {
  const AutostartPanel({super.key, required this.client, required this.locale});
  final ConsultationClient client;
  final String locale;
  @override
  State<AutostartPanel> createState() => _AutostartPanelState();
}

class _AutostartPanelState extends State<AutostartPanel> {
  bool _confirming = false;
  bool _confirmationChanged = false;

  Future<void> _confirm() async {
    final client = widget.client;
    if (_confirming || !client.canSetAutostart) return;
    final readback = client.autostart!;
    final session = client.session;
    final requested = !readback.enabled!;
    final l = Labels(widget.locale);
    setState(() {
      _confirming = true;
      _confirmationChanged = false;
    });
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 540),
        scrollable: true,
        title: Text(
          l[requested ? 'autostartConfirmEnable' : 'autostartConfirmDisable'],
        ),
        content: Text(l['autostartConfirmScope']),
        actions: [
          TextButton(
            key: const ValueKey('autostart.cancel'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(l['autostartCancel']),
          ),
          Semantics(identifier: 'autostart.confirm', child: FilledButton(
            key: const ValueKey('autostart.confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l['autostartConfirm']),
          )),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => _confirming = false);
    if (confirmed != true) return;
    if (!identical(client, widget.client) ||
        client.session != session ||
        !client.canSetAutostart ||
        !identical(client.autostart, readback)) {
      setState(() => _confirmationChanged = true);
      return;
    }
    await client.setAutostart(requested, expectedEnabled: readback.enabled!);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.client,
    builder: (context, _) {
      final client = widget.client;
      final l = Labels(widget.locale);
      final native = client.autostart;
      final enabled = native?.enabled;
      final theme = Theme.of(context);
      return _Card(
        children: [
          Text(l['autostartTitle'], style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(l['autostartScope']),
          const SizedBox(height: 10),
          Semantics(
            key: const ValueKey('autostart.actual'),
            liveRegion: true,
            child: Text(
              '${l['autostartActual']}: ${l[enabled == null
                  ? 'unknown'
                  : enabled
                  ? 'autostartEnabled'
                  : 'autostartDisabled']}',
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (client.autostartStale)
            _Warning(
              key: const ValueKey('autostart.stale'),
              text: l['autostartPrevious'],
            ),
          if (native?.reason?.isNotEmpty ?? false)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SelectableText(native!.reason!),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Semantics(identifier: 'autostart.refresh', enabled: client.canRequest && !_confirming,
                child: OutlinedButton.icon(
                key: const ValueKey('autostart.refresh'),
                onPressed: client.canRequest && !_confirming
                    ? () => client.refreshAutostart()
                    : null,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(l['queryRefresh']),
              )),
              Semantics(identifier: 'autostart.change',
                enabled: client.canSetAutostart && !_confirming, button: true,
                child: OutlinedButton.icon(
                key: const ValueKey('autostart.change'),
                onPressed: client.canSetAutostart && !_confirming
                    ? _confirm
                    : null,
                icon: const Icon(Icons.power_settings_new, size: 18),
                label: Text(
                  l[enabled == null
                      ? 'autostartChange'
                      : enabled
                      ? 'autostartDisable'
                      : 'autostartEnable'],
                ),
              )),
            ],
          ),
          _Availability(client: client, labels: l),
          if (client.autostartDisabledReason != null &&
              client.autostartDisabledReason != client.disabledReason)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l[client.autostartDisabledReason!],
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (_confirmationChanged)
            _Warning(text: l['autostartConfirmationChanged']),
          _Status(status: client.autostartStatus, labels: l, name: 'autostart'),
        ],
      );
    },
  );
}

class _Availability extends StatelessWidget {
  const _Availability({required this.client, required this.labels});
  final ConsultationClient client;
  final Labels labels;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (client.disabledReason != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            labels[client.disabledReason!],
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      if (client.reason?.isNotEmpty ?? false)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: SelectableText(
            client.reason!,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ],
  );
}

class _Status extends StatelessWidget {
  const _Status({
    required this.status,
    required this.labels,
    required this.name,
  });
  final QueryStatus status;
  final Labels labels;
  final String name;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (status.busy)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: LinearProgressIndicator(
            value: MediaQuery.disableAnimationsOf(context) ? 0.5 : null,
          ),
        ),
      if (status.state != QueryState.idle)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            key: ValueKey('$name.status'),
            liveRegion: true,
            child: Text(labels['query${status.state.name}']),
          ),
        ),
      if (status.localIssue != null) _Warning(text: labels[status.localIssue!]),
      if (status.code != null)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: SelectableText('${labels['queryCode']}: ${status.code}'),
        ),
      if (status.detail != null)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: SelectableText(status.detail!),
        ),
    ],
  );
}

class _Warning extends StatelessWidget {
  const _Warning({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: McwSpace.sm),
    child: McwNoticeBanner(
      text: text,
      tone: McwStatusTone.warning,
      selectable: true,
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => McwSurface(
    padding: const EdgeInsets.all(McwSpace.panelPadding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
