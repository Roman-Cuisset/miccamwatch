import 'package:flutter/material.dart';

import 'design_tokens.dart';
import 'mcw_theme.dart';

/// Canonical flat desktop card surface matching Octelyo's depth & borders.
class McwSurface extends StatelessWidget {
  const McwSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(McwSpace.cardPadding),
    this.color,
    this.borderColor,
    this.radius = McwRadius.card,
    this.expandWidth = true,
    this.clipBehavior = Clip.none,
  });

  const McwSurface.compact({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(McwSpace.cardCompactPadding),
    this.color,
    this.borderColor,
    this.expandWidth = true,
    this.clipBehavior = Clip.none,
  }) : radius = McwRadius.cardCompact;

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final bool expandWidth;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final body = Padding(padding: padding, child: child);
    return RepaintBoundary(
      child: Material(
        color: color ?? c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: borderColor ?? c.border),
        ),
        clipBehavior: clipBehavior,
        child: expandWidth ? SizedBox(width: double.infinity, child: body) : body,
      ),
    );
  }
}

/// Section header with optional subtitle and trailing action.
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
      padding: const EdgeInsets.only(bottom: McwSpace.sm + 2),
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
                  const SizedBox(height: 2),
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

/// Compact pill badge (used strictly for status/version tags, never buttons).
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
        horizontal: compact ? 8 : 10,
        vertical: compact ? 2.5 : 3.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: McwRadius.pillBorder,
        border: Border.all(color: border.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 11.5 : 12.5, color: iconColor),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: McwColors.fontFamily,
                fontFamilyFallback: McwColors.fontFallbacks,
                fontSize: compact ? 11 : 11.5,
                height: 1.2,
                letterSpacing: 0,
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

/// Refined 40×40 icon tile for resource hero cards.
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
        borderRadius: McwRadius.cardCompactBorder,
        border: Border.all(color: border),
      ),
      child: Icon(icon, size: size * 0.50, color: iconColor),
    );
  }
}

/// Calm inline banner for real warnings, errors, stale states or important notes.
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
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: McwRadius.cardCompactBorder,
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(resolvedIcon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: selectable ? SelectableText(text, style: style) : Text(text, style: style),
          ),
        ],
      ),
    );
  }
}

/// Octelyo-style horizontal category underline tab bar.
class McwCategoryTabs<T> extends StatelessWidget {
  const McwCategoryTabs({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<({T value, String label, String? id})> items;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.borderSubtle)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final item in items)
              Semantics(
                identifier: item.id,
                selected: item.value == selected,
                button: true,
                child: InkWell(
                  key: item.id == null ? null : ValueKey(item.id!),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                  onTap: () => onSelected(item.value),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: item.value == selected ? c.accent : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      item.label,
                      style: c.body.copyWith(
                        fontWeight: item.value == selected ? FontWeight.w600 : FontWeight.w500,
                        color: item.value == selected ? c.textPrimary : c.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Balanced horizontal setting row with responsive stacking for narrow viewports.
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
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: LayoutBuilder(builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final label = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: c.body.copyWith(fontWeight: FontWeight.w500)),
                if (description != null) ...[
                  const SizedBox(height: 3),
                  Text(description!, style: c.muted),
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
                const SizedBox(width: McwSpace.xl),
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

/// Preserves [SwitchListTile] widget type, keyboard/focus handling and semantics
/// for full accessibility and test compatibility while rendering Octelyo's
/// refined 40×20 desktop Fluent toggle proportions.
class McwSwitchRow extends StatefulWidget {
  const McwSwitchRow({
    super.key,
    this.tileKey,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Key? tileKey;
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<McwSwitchRow> createState() => _McwSwitchRowState();
}

class _McwSwitchRowState extends State<McwSwitchRow> {
  static final Expando<ThemeData> _transparentSwitchThemes = Expando<ThemeData>('mcwSwitchTheme');
  final ValueNotifier<bool> _focused = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _hovered = ValueNotifier<bool>(false);
  late final Listenable _visualState = Listenable.merge([_focused, _hovered]);
  bool _animateToggle = false;

  @override
  void didUpdateWidget(covariant McwSwitchRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _animateToggle = oldWidget.value != widget.value;
  }

  @override
  void dispose() {
    _focused.dispose();
    _hovered.dispose();
    super.dispose();
  }

  static ThemeData _switchThemeFor(ThemeData baseTheme) {
    final cached = _transparentSwitchThemes[baseTheme];
    if (cached != null) return cached;
    final derived = baseTheme.copyWith(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      switchTheme: baseTheme.switchTheme.copyWith(
        trackColor: const WidgetStatePropertyAll(Colors.transparent),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: const WidgetStatePropertyAll(Colors.transparent),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        splashRadius: 0,
        padding: EdgeInsets.zero,
      ),
    );
    _transparentSwitchThemes[baseTheme] = derived;
    return derived;
  }

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    final baseTheme = Theme.of(context);
    final enabled = widget.onChanged != null;
    final selected = widget.value;
    final animDuration = _animateToggle ? McwDuration.fast : McwDuration.none;
    final knobSize = selected ? 14.0 : 12.0;

    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (_focused.value != focused) _focused.value = focused;
      },
      child: MouseRegion(
        onEnter: (_) {
          if (!_hovered.value) _hovered.value = true;
        },
        onExit: (_) {
          if (_hovered.value) _hovered.value = false;
        },
        child: Stack(
          alignment: Alignment.centerRight,
          children: [
            Theme(
              data: _switchThemeFor(baseTheme),
              child: SwitchListTile(
                key: widget.tileKey,
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: widget.title,
                subtitle: widget.subtitle,
                value: widget.value,
                onChanged: widget.onChanged,
              ),
            ),
            IgnorePointer(
              child: RepaintBoundary(
                child: ListenableBuilder(
                  listenable: _visualState,
                  builder: (context, _) {
                    final hovered = _hovered.value;
                    final focused = _focused.value;
                    final trackColor = !enabled
                        ? c.surfaceSubtle
                        : selected
                            ? (hovered ? c.accentHover : c.accent)
                            : (hovered ? c.navHover : Colors.transparent);
                    final borderColor = !enabled
                        ? c.borderSubtle
                        : selected
                            ? (hovered ? c.accentHover : c.accent)
                            : (hovered ? c.textSecondary : c.textMuted);
                    final knobColor = !enabled
                        ? c.disabledText
                        : selected
                            ? c.accentForeground
                            : c.textPrimary;
                    return Container(
                      margin: const EdgeInsets.only(right: 4),
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: focused ? c.accent : Colors.transparent,
                          width: 1.5,
                        ),
                      ),
                      child: AnimatedContainer(
                        duration: animDuration,
                        curve: Curves.easeOut,
                        width: 40,
                        height: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        alignment: selected ? Alignment.centerRight : Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: trackColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: borderColor, width: 1.25),
                        ),
                        child: AnimatedContainer(
                          duration: animDuration,
                          curve: Curves.easeOut,
                          width: knobSize,
                          height: knobSize,
                          decoration: BoxDecoration(
                            color: knobColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clean key/value metadata row.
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
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(label, style: c.secondary)),
        const SizedBox(width: McwSpace.md),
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

/// Calm, human empty state with optional explanatory secondary note.
class McwEmptyState extends StatelessWidget {
  const McwEmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.detail,
  });

  final IconData icon;
  final String message;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final c = McwColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surfaceSubtle,
              borderRadius: McwRadius.controlBorder,
              border: Border.all(color: c.borderSubtle),
            ),
            child: Icon(icon, size: 17, color: c.textMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message, style: c.body.copyWith(fontWeight: FontWeight.w500)),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(detail!, style: c.muted),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Application observation row prepared for future M2/M3 extensions.
///
/// [metadataChips] (future local network metadata in M3) and
/// [trailingActions] (future per-app protections in M2) stay empty in M1.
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
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: McwRadius.controlBorder,
                  border: Border.all(color: border),
                ),
                child: Icon(icon, size: 17, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(name, style: c.bodyStrong),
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
                const SizedBox(width: McwSpace.md),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (durationLabel != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: c.surfaceSubtle,
                          borderRadius: McwRadius.smBorder,
                          border: Border.all(color: c.borderSubtle),
                        ),
                        child: Text(durationLabel!, style: c.numeric.copyWith(color: c.textPrimary)),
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

/// Secondary desktop button style (Octelyo `secondaryBtn` — solid subtle fill + border).
ButtonStyle mcwSecondaryButtonStyle(
  BuildContext context, {
  bool selected = false,
  bool danger = false,
  bool compact = false,
}) {
  final c = McwColors.of(context);
  final baseStyle = Theme.of(context).textTheme.labelMedium;
  return ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, compact ? 28 : McwSize.buttonStandardHeight)),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: compact ? 10 : 13, vertical: compact ? 5 : 7),
    ),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    elevation: const WidgetStatePropertyAll(0),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: McwRadius.controlBorder)),
    textStyle: WidgetStatePropertyAll(
      (baseStyle ?? const TextStyle()).copyWith(
        fontSize: 12.5,
        height: 1.15,
        letterSpacing: 0,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
    ),
    iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return c.surfaceSubtle;
      if (selected) return c.accentTint;
      if (danger && states.contains(WidgetState.hovered)) return c.activeTint;
      if (states.contains(WidgetState.hovered)) return c.controlHover;
      return c.controlBg;
    }),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return c.disabledText;
      if (danger) return c.active;
      return c.textPrimary;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: danger ? c.active : c.accent, width: 1.5);
      }
      if (states.contains(WidgetState.disabled)) {
        return BorderSide(color: c.borderSubtle);
      }
      if (selected) return BorderSide(color: c.accent);
      if (danger) return BorderSide(color: c.activeBorder);
      return BorderSide(color: c.border);
    }),
  );
}

/// Primary accent button style (Octelyo `primaryBtn` — crisp solid emerald).
ButtonStyle mcwPrimaryButtonStyle(BuildContext context, {bool danger = false}) {
  final c = McwColors.of(context);
  final baseStyle = Theme.of(context).textTheme.labelLarge;
  return ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, McwSize.buttonPrimaryHeight)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 15, vertical: 8)),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    elevation: const WidgetStatePropertyAll(0),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: McwRadius.controlBorder)),
    textStyle: WidgetStatePropertyAll(
      (baseStyle ?? const TextStyle()).copyWith(
        fontSize: 13,
        height: 1.15,
        letterSpacing: 0,
        fontWeight: FontWeight.w600,
      ),
    ),
    iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return c.controlBg;
      if (danger) {
        return states.contains(WidgetState.hovered)
            ? c.active.withValues(alpha: 0.88)
            : c.active;
      }
      if (states.contains(WidgetState.hovered)) return c.accentHover;
      return c.accent;
    }),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return c.disabledText;
      return danger ? Colors.white : c.accentForeground;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: c.textPrimary, width: 1.5);
      }
      if (states.contains(WidgetState.disabled)) {
        return BorderSide(color: c.borderSubtle);
      }
      return BorderSide.none;
    }),
  );
}

/// Alias keeping existing call sites clean while elevating to real desktop buttons.
ButtonStyle mcwCompactButtonStyle(BuildContext context, {bool danger = false}) =>
    mcwSecondaryButtonStyle(context, danger: danger);

/// Subtle accent-tinted protection action button (comfortable 34 px desktop height).
ButtonStyle mcwTonalButtonStyle(BuildContext context, {bool compact = false}) {
  final c = McwColors.of(context);
  final baseStyle = Theme.of(context).textTheme.labelLarge;
  return ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, compact ? 28 : McwSize.buttonStandardHeight)),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: compact ? 5 : 7),
    ),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    elevation: const WidgetStatePropertyAll(0),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: McwRadius.controlBorder)),
    textStyle: WidgetStatePropertyAll(
      (baseStyle ?? const TextStyle()).copyWith(
        fontSize: 12.5,
        height: 1.15,
        letterSpacing: 0,
        fontWeight: FontWeight.w600,
      ),
    ),
    iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return c.surfaceSubtle;
      if (states.contains(WidgetState.hovered)) {
        return c.accent.withValues(alpha: c.dark ? 0.28 : 0.18);
      }
      return c.accentTint;
    }),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return c.disabledText;
      return c.accentText;
    }),
    side: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: c.accent, width: 1.5);
      }
      if (states.contains(WidgetState.disabled)) {
        return BorderSide(color: c.borderSubtle);
      }
      return BorderSide(color: c.accent.withValues(alpha: c.dark ? 0.65 : 0.55));
    }),
  );
}
