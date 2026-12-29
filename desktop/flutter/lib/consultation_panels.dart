import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'consultation.dart';
import 'consultation_model.dart';
import 'labels.dart';
import 'tools_panels.dart';
import 'theme/design_tokens.dart';
import 'theme/mcw_components.dart';
import 'theme/mcw_theme.dart';

final RegExp _historyPathSeparator = RegExp(r'[/\\]');
final RegExp _historyExeSuffix = RegExp(r'\.(exe|bin|app)$', caseSensitive: false);

class HistoryPanel extends StatefulWidget {
  const HistoryPanel({
    super.key,
    required this.client,
    required this.locale,
    this.advanced = true,
    this.useViewport = false,
    this.viewportPadding = EdgeInsets.zero,
    this.maxContentWidth,
    this.viewportHeader,
    this.viewportFooter,
  });
  final ConsultationClient client;
  final String locale;
  final bool advanced;
  final bool useViewport;
  final EdgeInsetsGeometry viewportPadding;
  final double? maxContentWidth;
  final Widget? viewportHeader;
  final Widget? viewportFooter;

  @override
  State<HistoryPanel> createState() => _HistoryPanelState();
}

class _HistoryPanelState extends State<HistoryPanel> {
  String search = '';
  String resource = 'all';
  bool confirmedOnly = false;
  List<HistoryEntry>? _cachedSource;
  String _cachedQuery = '';
  String _cachedResource = 'all';
  bool _cachedConfirmedOnly = false;
  List<HistoryEntry> _cachedEntries = const [];
  final Map<String, DateTime> _parsedTimes = {};
  final Map<String, String> _formattedTimes = {};
  String? _formattedLocale;
  bool? _formatted24h;
  ConsultationClient get client => widget.client;
  String get locale => widget.locale;

  List<HistoryEntry> _filterEntries(List<HistoryEntry> source) {
    final query = search.trim().toLowerCase();
    if (identical(source, _cachedSource) &&
        query == _cachedQuery &&
        resource == _cachedResource &&
        confirmedOnly == _cachedConfirmedOnly) {
      return _cachedEntries;
    }
    if (!identical(source, _cachedSource)) {
      _parsedTimes.clear();
      _formattedTimes.clear();
    }
    final advanced = widget.advanced;
    final filtered = source.where((entry) =>
      (resource == 'all' || entry.resource == resource) &&
      (!confirmedOnly || entry.activity == 'active') &&
      (query.isEmpty ||
          (entry.application ?? '').toLowerCase().contains(query) ||
          (advanced && (entry.pid?.toString() ?? '').contains(query)))).toList(growable: false);
    _cachedSource = source;
    _cachedQuery = query;
    _cachedResource = resource;
    _cachedConfirmedOnly = confirmedOnly;
    _cachedEntries = filtered;
    return filtered;
  }

  DateTime _parseLocalTime(String observedAt) =>
      _parsedTimes.putIfAbsent(observedAt, () => DateTime.parse(observedAt).toLocal());

  String _formatEntryTime(BuildContext context, String observedAt) {
    final use24h = MediaQuery.alwaysUse24HourFormatOf(context);
    if (_formattedLocale != locale || _formatted24h != use24h) {
      _formattedTimes.clear();
      _formattedLocale = locale;
      _formatted24h = use24h;
    }
    return _formattedTimes.putIfAbsent(
      observedAt,
      () => formatLocalDateTime(context, _parseLocalTime(observedAt)),
    );
  }

  Widget _tableHeader(McwColors c, Labels l, bool advanced) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: c.surfaceSubtle,
      border: Border(bottom: BorderSide(color: c.borderSubtle)),
    ),
    child: Row(
      children: [
        const SizedBox(width: 36),
        if (advanced) ...[
          Expanded(
            flex: 2,
            child: Text(l['historyColResource'], style: c.sectionLabel),
          ),
          Expanded(
            flex: 3,
            child: Text(l['historyColEvent'], style: c.sectionLabel),
          ),
        ] else
          Expanded(
            flex: 6,
            child: Text(l['historyColEvent'], style: c.sectionLabel),
          ),
        Expanded(
          flex: 5,
          child: Text(l['historyColApp'], style: c.sectionLabel),
        ),
        SizedBox(
          width: 136,
          child: Text(
            l['historyColTime'],
            style: c.sectionLabel,
            textAlign: TextAlign.right,
          ),
        ),
        const SizedBox(width: 28),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: client,
    builder: (context, _) {
      final l = Labels(locale);
      final c = McwColors.of(context);
      final advanced = widget.advanced;
      final entries = _filterEntries(client.entries);

      final toolbar = McwSurface.compact(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(builder: (context, constraints) {
              final buttons = Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    identifier: 'history.refresh',
                    enabled: client.canRequest,
                    child: OutlinedButton.icon(
                      key: const ValueKey('history.refresh'),
                      style: mcwSecondaryButtonStyle(context),
                      onPressed: client.canRequest ? () => client.refreshHistory() : null,
                      icon: const Icon(Icons.refresh, size: McwSize.iconMd),
                      label: Text(l['queryRefresh']),
                    ),
                  ),
                  Semantics(
                    identifier: 'history.clear',
                    enabled: client.canRequest,
                    child: TextButton.icon(
                      key: const ValueKey('history.clear'),
                      style: mcwSecondaryButtonStyle(context, danger: true),
                      onPressed: client.canRequest
                          ? () => clearRecordedHistory(context, client, l)
                          : null,
                      icon: const Icon(Icons.delete_outline, size: McwSize.iconMd),
                      label: Text(l['clearHistory']),
                    ),
                  ),
                ],
              );
              final info = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l[advanced ? 'historyScope' : 'historyLocalTime'], style: c.secondary),
                  if (advanced) ...[
                    const SizedBox(height: 2),
                    Text(l['historyOrdering'], style: c.muted),
                  ],
                ],
              );
              final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
              if (constraints.maxWidth < 680 || textScale > 1.3) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    buttons,
                    const SizedBox(height: 8),
                    info,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: info),
                  const SizedBox(width: McwSpace.md),
                  Flexible(child: Align(alignment: Alignment.centerRight, child: buttons)),
                ],
              );
            }),
            _Availability(client: client, labels: l),
            _Status(status: client.historyStatus, labels: l, name: 'history', hideSuccess: true),
          ],
        ),
      );

      final notices = <Widget>[
        if (client.historyStale)
          _Warning(
            key: const ValueKey('history.stale'),
            text: l['historyPrevious'],
          ),
        if (client.historyIncomplete) _Warning(text: l['historyPartial']),
        if (advanced) for (final issue in client.historyIssues) _Warning(text: issue),
      ];

      final filtersBlock = client.historyLoaded
          ? LayoutBuilder(builder: (context, constraints) {
              final searchField = TextField(
                key: const ValueKey('history.search'),
                style: c.body,
                decoration: InputDecoration(
                  hintText: l[advanced ? 'historySearch' : 'historySearchApp'],
                  prefixIcon: const Icon(Icons.search, size: McwSize.iconMd),
                  prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                ),
                onChanged: (value) => setState(() => search = value),
              );
              final filters = Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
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
              );
              final count = Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: c.surfaceSubtle,
                  borderRadius: McwRadius.pillBorder,
                  border: Border.all(color: c.borderSubtle),
                ),
                child: Text(
                  '${entries.length} / ${client.entries.length} ${l['historyResultsCount']}',
                  style: c.numeric.copyWith(fontSize: 11.5),
                ),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (constraints.maxWidth < 520) ...[
                    searchField,
                    const SizedBox(height: McwSpace.sm),
                    Align(alignment: Alignment.centerLeft, child: count),
                  ] else
                    Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: McwSpace.md),
                        count,
                      ],
                    ),
                  const SizedBox(height: McwSpace.sm),
                  filters,
                ],
              );
            })
          : null;

      final moreRow = client.historyLoaded
          ? Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('history.more'),
                  style: mcwSecondaryButtonStyle(context),
                  onPressed: client.canLoadMore ? () => client.loadMore() : null,
                  icon: const Icon(Icons.expand_more, size: McwSize.iconMd),
                  label: Text(l['historyMore']),
                ),
                if (!client.historyStale &&
                    client.nextCursor == null &&
                    client.historyStatus.state == QueryState.succeeded)
                  Text(l['historyEnd'], style: c.muted),
              ],
            )
          : null;

      if (widget.useViewport) {
        return LayoutBuilder(builder: (context, constraints) {
          final horizontalPad = widget.viewportPadding.resolve(Directionality.of(context));
          final innerMax = widget.maxContentWidth;
          final availableWidth = constraints.maxWidth - horizontalPad.horizontal;
          final sideInset = innerMax != null && availableWidth > innerMax
              ? (availableWidth - innerMax) / 2
              : 0.0;
          final contentWidth = innerMax != null && availableWidth > innerMax
              ? innerMax
              : availableWidth;
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final tableMode = contentWidth >= 620 && textScale <= 1.35;
          final padding = EdgeInsets.fromLTRB(
            horizontalPad.left + sideInset,
            horizontalPad.top,
            horizontalPad.right + sideInset,
            horizontalPad.bottom,
          );
          final hasRows = client.historyLoaded && entries.isNotEmpty;
          return CustomScrollView(
            key: const ValueKey('history.viewport'),
            scrollCacheExtent: const ScrollCacheExtent.pixels(480),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(padding.left, padding.top, padding.right, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.viewportHeader != null) widget.viewportHeader!,
                      toolbar,
                      ...notices,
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
                      if (filtersBlock != null) ...[
                        const SizedBox(height: McwSpace.cardGap),
                        filtersBlock,
                        const SizedBox(height: McwSpace.sm + 2),
                      ],
                      if (client.historyLoaded && entries.isEmpty)
                        McwSurface(
                          key: const ValueKey('history.empty'),
                          child: McwEmptyState(
                            icon: Icons.filter_list_off_outlined,
                            message: l[client.entries.isEmpty ? 'historyEmpty' : 'viewNoMatchingRows'],
                          ),
                        ),
                      if (hasRows)
                        DecoratedBox(
                          key: const ValueKey('history.records'),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(McwRadius.card)),
                            border: Border(
                              top: BorderSide(color: c.border),
                              left: BorderSide(color: c.border),
                              right: BorderSide(color: c.border),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(McwRadius.card)),
                            child: tableMode ? _tableHeader(c, l, advanced) : const SizedBox(height: 2),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (hasRows)
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: padding.left),
                  sliver: SliverList.builder(
                    itemCount: entries.length,
                    itemBuilder: (context, i) {
                      final entry = entries[i];
                      final isLast = i == entries.length - 1;
                      final row = _HistoryRecord(
                        key: ValueKey('history.entry.$i'),
                        entry: entry,
                        formattedTime: _formatEntryTime(context, entry.observedAt),
                        labels: l,
                        advanced: advanced,
                        tableMode: tableMode,
                      );
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: isLast
                              ? const BorderRadius.vertical(bottom: Radius.circular(McwRadius.card))
                              : null,
                          border: Border(
                            left: BorderSide(color: c.border),
                            right: BorderSide(color: c.border),
                            bottom: isLast ? BorderSide(color: c.border) : BorderSide.none,
                          ),
                        ),
                        child: isLast
                            ? ClipRRect(
                                borderRadius: const BorderRadius.vertical(
                                  bottom: Radius.circular(McwRadius.card),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    if (i > 0) Divider(color: c.borderSubtle, height: 1),
                                    row,
                                  ],
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (i > 0) Divider(color: c.borderSubtle, height: 1),
                                  row,
                                ],
                              ),
                      );
                    },
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(padding.left, 0, padding.right, padding.bottom),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (moreRow != null) ...[
                        const SizedBox(height: McwSpace.sm + 2),
                        moreRow,
                      ],
                      if (widget.viewportFooter != null) widget.viewportFooter!,
                    ],
                  ),
                ),
              ),
            ],
          );
        });
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toolbar,
          ...notices,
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
            filtersBlock!,
            const SizedBox(height: McwSpace.sm + 2),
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
                padding: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(builder: (context, constraints) {
                  final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
                  final tableMode = constraints.maxWidth >= 620 && textScale <= 1.35;
                  return Column(
                    key: const ValueKey('history.records'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (tableMode) _tableHeader(c, l, advanced),
                      for (var i = 0; i < entries.length; i++) ...[
                        if (i > 0) Divider(color: c.borderSubtle, height: 1),
                        _HistoryRecord(
                          key: ValueKey('history.entry.$i'),
                          entry: entries[i],
                          formattedTime: _formatEntryTime(context, entries[i].observedAt),
                          labels: l,
                          advanced: advanced,
                          tableMode: tableMode,
                        ),
                      ],
                    ],
                  );
                }),
              ),
            const SizedBox(height: McwSpace.sm + 2),
            moreRow!,
          ],
        ],
      );
    },
  );
}

class _HistoryRecord extends StatefulWidget {
  const _HistoryRecord({
    super.key,
    required this.entry,
    required this.formattedTime,
    required this.labels,
    required this.advanced,
    required this.tableMode,
  });
  final HistoryEntry entry;
  final String formattedTime;
  final Labels labels;
  final bool advanced;
  final bool tableMode;

  @override
  State<_HistoryRecord> createState() => _HistoryRecordState();
}

class _HistoryRecordState extends State<_HistoryRecord> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final entry = widget.entry;
    final labels = widget.labels;
    final timeText = widget.formattedTime;
    final action = switch (entry.activity) {
      'active' when const ['start', 'update', 'stop'].contains(entry.action) => labels[entry.action],
      'active' => labels['active'],
      'ready' => labels['readyUnconfirmed'],
      _ => labels['unknown'],
    };
    final application = entry.application;
    final localizedApp = application == 'Unattributed camera stream'
        ? labels['unattributedCameraStream']
        : application;
    final isPathLike =
        application != null && _historyPathSeparator.hasMatch(application);
    final friendlyApp = localizedApp != null && !isPathLike
        ? localizedApp.replaceFirst(_historyExeSuffix, '')
        : null;
    final showApplication = friendlyApp != null && friendlyApp.isNotEmpty;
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

    final iconBox = Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: McwRadius.smBorder,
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
    );

    final chevron = Icon(
      _expanded ? Icons.expand_more : Icons.chevron_right,
      size: 17,
      color: c.textMuted,
    );

    final showDrawer = _expanded || (widget.advanced && !widget.tableMode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          hoverColor: c.navHover,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: McwSize.historyRowMinHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: widget.tableMode
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        iconBox,
                        const SizedBox(width: 10),
                        if (widget.advanced) ...[
                          Expanded(
                            flex: 2,
                            child: Text(
                              labels[entry.resource],
                              style: c.body.copyWith(fontWeight: FontWeight.w500),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              action,
                              style: c.secondary.copyWith(
                                color: isActive && !isStop ? c.active : c.textSecondary,
                                fontWeight: isActive && !isStop ? FontWeight.w500 : FontWeight.w400,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ] else
                          Expanded(
                            flex: 6,
                            child: Text(
                              '${labels[entry.resource]} · $action',
                              style: c.body.copyWith(
                                color: isActive && !isStop
                                    ? c.active
                                    : entry.activity == 'ready'
                                        ? c.warning
                                        : c.textPrimary,
                                fontWeight: isActive && !isStop ? FontWeight.w500 : FontWeight.w400,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        Expanded(
                          flex: 5,
                          child: Tooltip(
                            message: localizedApp ?? '—',
                            child: Text(
                              widget.advanced
                                  ? (localizedApp ?? '—')
                                  : (showApplication ? friendlyApp : '—'),
                              style: (showApplication || (widget.advanced && localizedApp != null))
                                  ? c.bodyStrong
                                  : c.muted,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 136,
                          child: Text(
                            timeText,
                            style: c.numeric.copyWith(fontSize: 12),
                            textAlign: TextAlign.right,
                            maxLines: 1,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Tooltip(
                          message: labels['details'],
                          child: chevron,
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        iconBox,
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 2,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (showApplication)
                                    Text(friendlyApp, style: c.bodyStrong),
                                  Text(
                                    '${labels[entry.resource]} · $action',
                                    style: showApplication ? c.secondary : c.bodyStrong,
                                  ),
                                ],
                              ),
                              Text(timeText, style: c.numeric.copyWith(fontSize: 11.5, color: c.textMuted)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Tooltip(
                          message: labels['details'],
                          child: chevron,
                        ),
                      ],
                    ),
            ),
          ),
        ),
        if (showDrawer)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(50, 8, 14, 10),
            decoration: BoxDecoration(
              color: c.surfaceSubtle,
              border: Border(top: BorderSide(color: c.borderSubtle)),
            ),
            child: Wrap(
              spacing: 18,
              runSpacing: 4,
              children: [
                if (application != null && !showApplication)
                  SelectableText(application, style: c.secondary),
                SelectableText(
                  entry.observedAt,
                  style: c.numeric.copyWith(fontSize: 11.5, color: c.textMuted),
                ),
                Text('${labels['historyActivity']}: ${labels[entry.activity]}', style: c.secondary),
                Text('${labels['confidence']}: ${labels[entry.confidence]}', style: c.secondary),
                Text(
                  '${labels['historyPid']}: ${entry.pid ?? labels['unknown']}',
                  style: c.numeric.copyWith(fontSize: 11.5, color: c.textSecondary),
                ),
              ],
            ),
          ),
      ],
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
      final c = McwColors.of(context);
      final report = client.report;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          McwSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l['reportTitle'], style: c.cardTitle),
                const SizedBox(height: 4),
                Text(l['reportScope'], style: c.secondary),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Semantics(
                      identifier: 'diagnostics.run',
                      enabled: client.canRequest,
                      child: OutlinedButton.icon(
                        key: const ValueKey('diagnostics.run'),
                        style: mcwTonalButtonStyle(context),
                        onPressed: client.canRequest ? () => client.refreshDiagnostics() : null,
                        icon: const Icon(Icons.fact_check_outlined, size: McwSize.iconMd),
                        label: Text(l[report == null ? 'reportRun' : 'queryRefresh']),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('diagnostics.copy'),
                      style: mcwSecondaryButtonStyle(context),
                      onPressed: report != null ? () => copyNativeDiagnostics(context, client, l) : null,
                      icon: const Icon(Icons.copy_outlined, size: McwSize.iconMd),
                      label: Text(l['copyDiagnostics']),
                    ),
                  ],
                ),
                _Availability(client: client, labels: l),
                _Status(
                  status: client.diagnosticsStatus,
                  labels: l,
                  name: 'diagnostics',
                  hideSuccess: true,
                ),
              ],
            ),
          ),
          if (client.diagnosticsStale)
            _Warning(
              key: const ValueKey('diagnostics.stale'),
              text: l['reportPrevious'],
            ),
          if (report != null) ...[
            const SizedBox(height: McwSpace.cardGap),
            McwSurface(
              key: const ValueKey('diagnostics.report'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 18,
                    runSpacing: 5,
                    children: [
                      SelectableText('${l['reportVersion']}: ${report.engineVersion}', style: c.bodyStrong),
                      SelectableText('${l['reportPlatform']}: ${report.platform}', style: c.body),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SelectableText('${l['observedAt']}: ${report.observedAt}', style: c.numeric),
                  if (report.incomplete) _Warning(text: l['reportIncomplete']),
                  if (report.checks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(l['reportNoChecks'], style: c.secondary),
                    ),
                  for (final check in report.checks) ...[
                    const SizedBox(height: 12),
                    Divider(color: c.borderSubtle, height: 1),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          switch (check.status) {
                            DiagnosticStatus.ok => Icons.check_circle_outline,
                            DiagnosticStatus.warning => Icons.warning_amber_outlined,
                            DiagnosticStatus.error => Icons.error_outline,
                            DiagnosticStatus.unknown => Icons.help_outline,
                          },
                          size: 16,
                          color: switch (check.status) {
                            DiagnosticStatus.ok => c.protectedIcon,
                            DiagnosticStatus.warning => c.warningIcon,
                            DiagnosticStatus.error => c.activeIcon,
                            DiagnosticStatus.unknown => c.unknownIcon,
                          },
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SelectableText(
                            '${l[check.name]} · ${l['check${check.status.name}']}',
                            style: c.bodyStrong,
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
                      }], style: c.body),
                      SelectableText(l['macosBannerUnverified'], style: c.secondary),
                      if (Platform.isMacOS && !client.diagnosticsStale &&
                          (check.detail.contains('macos_authorization=denied') ||
                           check.detail.contains('macos_authorization=authorized_without_alerts')))
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.settings_outlined, size: McwSize.iconMd),
                              onPressed: () => _openNotificationSettings(context, l),
                              label: Text(l['openNotificationSettings']),
                            ),
                          ),
                        ),
                    ],
                    SelectableText(check.detail, style: c.secondary),
                    if (check.remedy != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: SelectableText(
                          '${l['reportRemedy']}: ${check.remedy}',
                          style: c.secondary.copyWith(color: c.textPrimary),
                        ),
                      ),
                  ],
                  if (report.limitations.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Divider(color: c.borderSubtle, height: 1),
                    const SizedBox(height: 10),
                    Text(l['reportLimitations'], style: c.bodyStrong),
                    for (final limitation in report.limitations)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: SelectableText(limitation, style: c.secondary),
                      ),
                  ],
                ],
              ),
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
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(labels['macosNotificationsDenied'])),
      );
    }
  }
}

class AutostartPanel extends StatefulWidget {
  const AutostartPanel({
    super.key,
    required this.client,
    required this.locale,
    this.advanced = true,
  });
  final ConsultationClient client;
  final String locale;
  final bool advanced;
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
        constraints: const BoxConstraints(maxWidth: 520),
        scrollable: true,
        title: Text(l[requested ? 'autostartConfirmEnable' : 'autostartConfirmDisable']),
        content: Text(l['autostartConfirmScope']),
        actions: [
          TextButton(
            key: const ValueKey('autostart.cancel'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(l['autostartCancel']),
          ),
          Semantics(
            identifier: 'autostart.confirm',
            child: FilledButton(
              key: const ValueKey('autostart.confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(l['autostartConfirm']),
            ),
          ),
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
      final c = McwColors.of(context);
      final native = client.autostart;
      final enabled = native?.enabled;
      final statusFailed = const [
        QueryState.failed,
        QueryState.rejected,
        QueryState.uncertain,
      ].contains(client.autostartStatus.state);
      final confirmedEnabled = client.autostartStale || statusFailed ? null : enabled;
      final tone = confirmedEnabled == true
          ? McwStatusTone.protected
          : confirmedEnabled == false
              ? McwStatusTone.unknown
              : McwStatusTone.warning;
      final statusText = widget.advanced
          ? '${l['autostartActual']}: ${l[confirmedEnabled == null ? 'unknown' : confirmedEnabled ? 'autostartEnabled' : 'autostartDisabled']}'
          : '${l['autostartSimpleLabel']} · ${l[confirmedEnabled == null ? 'autostartUnconfirmed' : confirmedEnabled ? 'autostartSimpleEnabled' : 'autostartSimpleDisabled']}';
      return McwSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(builder: (context, constraints) {
              final badge = Semantics(
                key: const ValueKey('autostart.actual'),
                liveRegion: true,
                child: McwStatusBadge(
                  label: statusText,
                  tone: tone,
                  icon: enabled == true
                      ? Icons.check_circle_outline
                      : enabled == false
                          ? Icons.power_settings_new
                          : Icons.help_outline,
                ),
              );
              final headerText = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l['autostartTitle'], style: c.cardTitle),
                  const SizedBox(height: 3),
                  Text(l['autostartScope'], style: c.secondary),
                ],
              );
              final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
              if (constraints.maxWidth < 600 || textScale > 1.3) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    headerText,
                    const SizedBox(height: 8),
                    badge,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: headerText),
                  const SizedBox(width: McwSpace.md),
                  Flexible(child: Align(alignment: Alignment.topRight, child: badge)),
                ],
              );
            }),
            if (client.autostartStale)
              _Warning(
                key: const ValueKey('autostart.stale'),
                text: l['autostartPrevious'],
              ),
            if (native?.reason?.isNotEmpty ?? false)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: SelectableText(native!.reason!, style: c.secondary),
              ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Semantics(
                  identifier: 'autostart.refresh',
                  enabled: client.canRequest && !_confirming,
                  child: OutlinedButton.icon(
                    key: const ValueKey('autostart.refresh'),
                    style: mcwSecondaryButtonStyle(context),
                    onPressed: client.canRequest && !_confirming
                        ? () => client.refreshAutostart()
                        : null,
                    icon: const Icon(Icons.refresh, size: McwSize.iconMd),
                    label: Text(l['queryRefresh']),
                  ),
                ),
                Semantics(
                  identifier: 'autostart.change',
                  enabled: client.canSetAutostart && !_confirming,
                  button: true,
                  child: OutlinedButton.icon(
                    key: const ValueKey('autostart.change'),
                    style: enabled == true
                        ? mcwSecondaryButtonStyle(context)
                        : mcwTonalButtonStyle(context),
                    onPressed: client.canSetAutostart && !_confirming ? _confirm : null,
                    icon: const Icon(Icons.power_settings_new, size: McwSize.iconMd),
                    label: Text(
                      l[enabled == null
                          ? 'autostartChange'
                          : enabled
                              ? 'autostartDisable'
                              : 'autostartEnable'],
                    ),
                  ),
                ),
              ],
            ),
            _Availability(client: client, labels: l),
            if (client.autostartDisabledReason != null &&
                client.autostartDisabledReason != client.disabledReason)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l[client.autostartDisabledReason!], style: c.muted),
              ),
            if (_confirmationChanged) _Warning(text: l['autostartConfirmationChanged']),
            _Status(
              status: client.autostartStatus,
              labels: l,
              name: 'autostart',
              hideSuccess: true,
            ),
          ],
        ),
      );
    },
  );
}

class _Availability extends StatelessWidget {
  const _Availability({required this.client, required this.labels});
  final ConsultationClient client;
  final Labels labels;
  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (client.disabledReason != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(labels[client.disabledReason!], style: c.muted),
          ),
        if (client.reason?.isNotEmpty ?? false)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: SelectableText(client.reason!, style: c.muted),
          ),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({
    required this.status,
    required this.labels,
    required this.name,
    this.hideSuccess = false,
  });
  final QueryStatus status;
  final Labels labels;
  final String name;
  final bool hideSuccess;
  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final showState = status.state != QueryState.idle &&
        !(hideSuccess && status.state == QueryState.succeeded && status.localIssue == null);
    final isWarning = const [
      QueryState.failed,
      QueryState.rejected,
      QueryState.uncertain,
    ].contains(status.state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status.busy)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: LinearProgressIndicator(
              value: MediaQuery.disableAnimationsOf(context) ? 0.5 : null,
            ),
          ),
        if (showState)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              key: ValueKey('$name.status'),
              liveRegion: true,
              child: McwNoticeBanner(
                text: labels['query${status.state.name}'],
                tone: isWarning ? McwStatusTone.active : McwStatusTone.info,
              ),
            ),
          ),
        if (status.localIssue != null) _Warning(text: labels[status.localIssue!]),
        if (status.code != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: SelectableText('${labels['queryCode']}: ${status.code}', style: c.muted),
          ),
        if (status.detail != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: SelectableText(status.detail!, style: c.secondary),
          ),
      ],
    );
  }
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
