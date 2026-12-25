import 'package:flutter/material.dart';

import 'design_tokens.dart';
import 'mcw_theme.dart';

/// Canonical flat desktop surface panel (replaces ad-hoc Card / _Card / _panel).
class McwSurface extends StatelessWidget {
  const McwSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(McwSpace.panelPadding),
    this.color,
    this.borderColor,
    this.expandWidth = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final bool expandWidth;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final body = Padding(padding: padding, child: child);
    return Material(
      color: color ?? c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: McwRadius.panelBorder,
        side: BorderSide(color: borderColor ?? c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: expandWidth ? SizedBox(width: double.infinity, child: body) : body,
    );
  }
}

/// Compact section header with optional trailing inline actions.
class McwSectionHeader extends StatelessWidget {
  const McwSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: McwSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: c.sectionTitle),
                if (subtitle != null) ...[
                  const SizedBox(height: McwSpace.xxs),
                  Text(subtitle!, style: c.secondary),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: McwSpace.sm),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Status badge combining icon + text label + semantic tint (never color alone).
class McwStatusBadge extends StatelessWidget {
  const McwStatusBadge({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
    this.compact = false,
  });

  final String label;
  final McwStatusTone tone;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final (fg, iconColor, bg, border) = c.toneColors(tone);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: McwRadius.badgeBorder,
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 12 : 13, color: iconColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: compact ? 11 : 11.5,
                height: 1.2,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact 34×34 icon tile used in Microphone / Camera cards.
class McwResourceIcon extends StatelessWidget {
  const McwResourceIcon({
    super.key,
    required this.icon,
    required this.tone,
    this.size = McwSize.resourceIconTile,
  });

  final IconData icon;
  final McwStatusTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final (_, iconColor, bg, border) = c.toneColors(tone);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: McwRadius.controlBorder,
        border: Border.all(color: border),
      ),
      child: Icon(icon, size: size * 0.54, color: iconColor),
    );
  }
}

/// Compact inline notice banner for warnings, errors, stale states, or info.
class McwNoticeBanner extends StatelessWidget {
  const McwNoticeBanner({
    super.key,
    required this.text,
    required this.tone,
    this.icon,
    this.selectable = false,
  });

  final String text;
  final McwStatusTone tone;
  final IconData? icon;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final (fg, iconColor, bg, border) = c.toneColors(tone);
    final resolvedIcon = icon ?? switch (tone) {
      McwStatusTone.active => Icons.error_outline,
      McwStatusTone.protected => Icons.verified_user_outlined,
      McwStatusTone.warning => Icons.warning_amber_outlined,
      McwStatusTone.unknown => Icons.help_outline,
      McwStatusTone.info => Icons.info_outline,
    };
    final style = c.secondary.copyWith(color: fg);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: McwRadius.controlBorder,
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(resolvedIcon, size: 15, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: selectable ? SelectableText(text, style: style) : Text(text, style: style),
          ),
        ],
      ),
    );
  }
}

/// Compact horizontal setting row that gracefully stacks on narrow viewports.
class McwSettingRow extends StatelessWidget {
  const McwSettingRow({
    super.key,
    required this.title,
    this.description,
    required this.control,
    this.showDivider = false,
  });

  final String title;
  final String? description;
  final Widget control;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: LayoutBuilder(builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final label = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: c.body.copyWith(fontWeight: FontWeight.w500)),
                if (description != null) ...[
                  const SizedBox(height: 2),
                  Text(description!, style: c.secondary),
                ],
              ],
            );
            if (constraints.maxWidth < 520 || textScale > 1.35) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  label,
                  const SizedBox(height: McwSpace.sm),
                  control,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: label),
                const SizedBox(width: McwSpace.lg),
                Flexible(child: Align(alignment: Alignment.centerRight, child: control)),
              ],
            );
          }),
        ),
        if (showDivider) Divider(color: c.borderSubtle, height: 1),
      ],
    );
  }
}

/// Compact aligned key/value metadata row with tabular figures.
class McwKeyValueRow extends StatelessWidget {
  const McwKeyValueRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.tabular = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: Text(label, style: c.secondary),
        ),
        const SizedBox(width: McwSpace.sm),
        Flexible(
          child: Text(
            value,
            style: c.secondary.copyWith(
              color: valueColor ?? c.textPrimary,
              fontWeight: FontWeight.w500,
              fontFeatures: tabular ? kTabularFigures : null,
            ),
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}

/// Sober empty state with icon + clear short explanation.
class McwEmptyState extends StatelessWidget {
  const McwEmptyState({
    super.key,
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 17, color: c.textMuted),
          const SizedBox(width: McwSpace.sm),
          Expanded(child: Text(message, style: c.secondary)),
        ],
      ),
    );
  }
}

/// Compact application row prepared for future M2/M3 extensions.
///
/// [metadataChips] (e.g. future local network context in M3) and
/// [trailingActions] (e.g. future per-app controls in M2) stay empty in v0.24.0 M1.
class McwApplicationRow extends StatelessWidget {
  const McwApplicationRow({
    super.key,
    required this.icon,
    required this.iconTone,
    required this.name,
    required this.summary,
    this.durationLabel,
    this.badges = const [],
    this.details = const [],
    this.metadataChips = const [],
    this.trailingActions = const [],
    this.showDivider = false,
  });

  final IconData icon;
  final McwStatusTone iconTone;
  final String name;
  final String summary;
  final String? durationLabel;
  final List<Widget> badges;
  final List<Widget> details;
  final List<Widget> metadataChips;
  final List<Widget> trailingActions;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final (_, iconColor, bg, border) = c.toneColors(iconTone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.only(top: 1),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: McwRadius.controlBorder,
                  border: Border.all(color: border),
                ),
                child: Icon(icon, size: 15, color: iconColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(name, style: c.body.copyWith(fontWeight: FontWeight.w600)),
                        ...badges,
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(summary, style: c.secondary),
                    if (details.isNotEmpty || metadataChips.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 12,
                        runSpacing: 3,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [...details, ...metadataChips],
                      ),
                    ],
                  ],
                ),
              ),
              if (durationLabel != null || trailingActions.isNotEmpty) ...[
                const SizedBox(width: McwSpace.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (durationLabel != null)
                      Text(
                        durationLabel!,
                        style: c.numeric,
                      ),
                    ...trailingActions,
                  ],
                ),
              ],
            ],
          ),
        ),
        if (showDivider) Divider(color: c.borderSubtle, height: 1),
      ],
    );
  }
}

/// Compact button style override for tight inline/toolbar actions (28 px).
ButtonStyle mcwCompactButtonStyle(BuildContext context, {bool danger = false}) {
  final c = McwColors.of(context);
  final baseStyle = Theme.of(context).textTheme.labelMedium;
  return ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, McwSize.buttonCompactHeight)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
    textStyle: WidgetStatePropertyAll(
      (baseStyle ?? const TextStyle()).copyWith(fontSize: 12, height: 1.15, fontWeight: FontWeight.w500),
    ),
    iconSize: const WidgetStatePropertyAll(McwSize.iconSm),
    foregroundColor: danger
        ? WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled) ? c.textMuted : c.active)
        : null,
  );
}

/// Subtle tonal action button (e.g. non-destructive secondary emphasis).
ButtonStyle mcwTonalButtonStyle(BuildContext context) {
  final c = McwColors.of(context);
  final baseStyle = Theme.of(context).textTheme.labelLarge;
  return ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, McwSize.buttonStandardHeight)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
    elevation: const WidgetStatePropertyAll(0),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: McwRadius.controlBorder)),
    textStyle: WidgetStatePropertyAll(
      (baseStyle ?? const TextStyle()).copyWith(fontSize: 13, height: 1.15, fontWeight: FontWeight.w500),
    ),
    iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return c.surfaceSubtle;
      if (states.contains(WidgetState.hovered)) {
        return c.accent.withValues(alpha: c.dark ? 0.24 : 0.16);
      }
      return c.accentSoft;
    }),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return c.textMuted;
      return c.accent;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: c.accent, width: 1.5);
      }
      if (states.contains(WidgetState.disabled)) {
        return BorderSide(color: c.border);
      }
      return BorderSide(color: c.accent.withValues(alpha: c.dark ? 0.42 : 0.30));
    }),
  );
}
