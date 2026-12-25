import 'package:flutter/material.dart';

import 'consultation.dart';
import 'labels.dart';
import 'session_model.dart';
import 'tools_model.dart';
import 'theme/design_tokens.dart';
import 'theme/mcw_components.dart';
import 'theme/mcw_theme.dart';

class ObservationSessionPanel extends StatefulWidget {
  const ObservationSessionPanel({
    super.key,
    required this.client,
    required this.locale,
    required this.status,
  });

  final ConsultationClient client;
  final String locale;
  final ObservationSession status;

  @override
  State<ObservationSessionPanel> createState() =>
      _ObservationSessionPanelState();
}

class _ObservationSessionPanelState extends State<ObservationSessionPanel> {
  ObservationSession? readback;
  String? readbackConnection;
  String? issue;
  bool busy = false;

  Labels get labels => Labels(widget.locale);

  @override
  void didUpdateWidget(ObservationSessionPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) readback = null;
  }

  Future<void> _request(ToolsRequest request, {String? confirmLabel}) async {
    final client = widget.client;
    if (busy || !client.canRequest) return;
    final connection = client.session;
    setState(() {
      busy = true;
      issue = null;
    });
    try {
      var report = await client.requestTools(request);
      if (!mounted || client.session != connection) return;
      if (confirmLabel != null) {
        final token = report.token;
        if (report.outcome != 'prepared' ||
            token == null ||
            report.data?['observation_confirmation'] != true) {
          throw const FormatException(
            'Invalid observation session preparation',
          );
        }
        final l = labels;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l[confirmLabel]),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: SingleChildScrollView(
                child: Text(
                  l[confirmLabel == 'sessionStart'
                      ? 'sessionConsent'
                      : 'sessionStopPrompt'],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l['autostartCancel']),
              ),
              Semantics(
                identifier: 'session.confirm',
                child: FilledButton(
                  key: const ValueKey('session.confirm'),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(l[confirmLabel]),
                ),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
        if (client.session != connection ||
            !client.operational ||
            !client.canRequest) {
          setState(() => issue = l['nativeContextChanged']);
          return;
        }
        report = await client.requestTools(ToolsRequest.sessionConfirm(token));
      }
      if (mounted && client.session == connection) {
        setState(() {
          readback = report.observationSession;
          readbackConnection = connection;
          issue = report.error;
        });
      }
    } on Object catch (error) {
      if (mounted && client.session == connection) {
        setState(() => issue = '${labels['nativeUnconfirmed']}\n$error');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.client,
    builder: (context, _) {
      final l = labels;
      final available = !busy && widget.client.canRequest;
      final operational = widget.client.operational;
      final status = readbackConnection == widget.client.session
          ? readback ?? widget.status
          : widget.status;
      final cadence = status.cadence;
      final selected = cadence.requestedMs ?? cadence.presentationMs;
      final options = {1000, 2000, 5000, cadence.nativeMs, selected}.toList()
        ..sort();
      final recording = status.phase == ObservationPhase.recording;
      final stopping = status.phase == ObservationPhase.stopping;
      final phase = switch (status.phase) {
        ObservationPhase.idle => 'sessionIdle',
        ObservationPhase.recording => 'sessionRecording',
        ObservationPhase.stopping => 'sessionStopping',
        ObservationPhase.failed => 'sessionFailed',
      };
      final phaseTone = switch (status.phase) {
        ObservationPhase.recording => McwStatusTone.active,
        ObservationPhase.stopping => McwStatusTone.warning,
        ObservationPhase.failed => McwStatusTone.active,
        ObservationPhase.idle => McwStatusTone.unknown,
      };
      final c = McwColors.of(context);
      return McwSurface(
        padding: const EdgeInsets.all(McwSpace.panelPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: McwSpace.sm,
              runSpacing: 6,
              children: [
                Text(l['observationSession'], style: c.cardTitle),
                McwStatusBadge(
                  key: const ValueKey('session.phase'),
                  label: l[phase],
                  tone: phaseTone,
                  icon: recording
                      ? Icons.fiber_manual_record
                      : stopping
                          ? Icons.hourglass_top_outlined
                          : status.phase == ObservationPhase.failed
                              ? Icons.error_outline
                              : Icons.pause_circle_outline,
                  compact: true,
                ),
              ],
            ),
            const SizedBox(height: McwSpace.sm),
            Wrap(
              spacing: McwSpace.xl,
              runSpacing: 4,
              children: [
                Text('${l['sessionNativeCadence']} · ${cadence.nativeMs} ms',
                    style: c.numeric),
                if (cadence.cameraInventoryMs case final inventory?)
                  Text('${l['sessionCameraCadence']} · $inventory ms',
                      style: c.numeric),
                Text(
                  '${l['sessionRequestedCadence']} · '
                  '${cadence.requestedMs == null ? '—' : '${cadence.requestedMs} ms'}',
                  style: c.numeric,
                ),
                Text('${l['sessionEffectiveCadence']} · ${cadence.presentationMs} ms',
                    style: c.numeric.copyWith(color: c.textPrimary)),
              ],
            ),
            if (operational) ...[
              const SizedBox(height: McwSpace.sm),
              Divider(color: c.borderSubtle, height: 1),
              const SizedBox(height: McwSpace.sm),
              LayoutBuilder(builder: (context, constraints) {
                final selector = Container(
                  height: McwSize.buttonStandardHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: McwRadius.controlBorder,
                    border: Border.all(color: c.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      key: const ValueKey('session.cadence'),
                      value: selected,
                      isDense: true,
                      style: c.numeric.copyWith(color: c.textPrimary),
                      items: options
                          .map(
                            (ms) => DropdownMenuItem(
                              value: ms,
                              child: Text('$ms ms'),
                            ),
                          )
                          .toList(),
                      onChanged: available && !stopping
                          ? (ms) {
                              if (ms != null) {
                                _request(ToolsRequest.sessionCadence(ms));
                              }
                            }
                          : null,
                    ),
                  ),
                );
                if (constraints.maxWidth < 520) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l['sessionPresentationOnly'], style: c.secondary),
                      const SizedBox(height: 6),
                      selector,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(
                      child: Text(l['sessionPresentationOnly'], style: c.secondary),
                    ),
                    const SizedBox(width: McwSpace.md),
                    selector,
                  ],
                );
              }),
            ],
            if (status.path case final path?) ...[
              const SizedBox(height: McwSpace.sm),
              Text(l['sessionFile'], style: c.caption),
              SelectableText(path, key: const ValueKey('session.path'), style: c.secondary),
              const SizedBox(height: 2),
                Wrap(
                  spacing: McwSpace.lg,
                  children: [
                    Text('${l['sessionEvents']} · ${status.events}',
                        key: const ValueKey('session.events'), style: c.numeric),
                    Text('${l['sessionBytes']} · ${status.bytes} / ${status.maxBytes}',
                        style: c.numeric),
                  ],
                ),
            ],
            if (status.error case final error?) ...[
              const SizedBox(height: McwSpace.sm),
              McwNoticeBanner(text: error, tone: McwStatusTone.active, selectable: true),
            ],
            if (issue case final detail?) ...[
              const SizedBox(height: McwSpace.sm),
              McwNoticeBanner(text: detail, tone: McwStatusTone.active, selectable: true),
            ],
            if (operational) ...[
              const SizedBox(height: McwSpace.md),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Semantics(
                    identifier: recording ? 'session.stop' : 'session.start',
                    child: FilledButton(
                      key: ValueKey(recording ? 'session.stop' : 'session.start'),
                      onPressed: available && !stopping
                          ? () => _request(
                              recording
                                  ? const ToolsRequest.sessionStop()
                                  : ToolsRequest.sessionStart(selected),
                              confirmLabel: recording
                                  ? 'sessionStop'
                                  : 'sessionStart',
                            )
                          : null,
                      child: Text(l[recording ? 'sessionStop' : 'sessionStart']),
                    ),
                  ),
                  Semantics(
                    identifier: 'session.read',
                    child: OutlinedButton(
                      key: const ValueKey('session.read'),
                      onPressed: available
                          ? () => _request(const ToolsRequest.sessionStatus())
                          : null,
                      child: Text(l['sessionReadback']),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    },
  );
}
