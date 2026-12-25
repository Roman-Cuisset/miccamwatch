import 'dart:io';

import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// Semantic color palette exposed as a [ThemeExtension] for light and dark modes.
///
/// Neutral slate/graphite surfaces inspired by high-trust desktop utilities,
/// paired with restrained semantic accents verified for WCAG 2.1 AA contrast.
@immutable
class McwColors extends ThemeExtension<McwColors> {
  const McwColors({
    required this.dark,
    required this.background,
    required this.sidebar,
    required this.surface,
    required this.surfaceSubtle,
    required this.surfaceHover,
    required this.border,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentHover,
    required this.accentSoft,
    required this.accentForeground,
    required this.active,
    required this.activeIcon,
    required this.activeTint,
    required this.activeBorder,
    required this.protected,
    required this.protectedIcon,
    required this.protectedTint,
    required this.protectedBorder,
    required this.warning,
    required this.warningIcon,
    required this.warningTint,
    required this.warningBorder,
    required this.unknown,
    required this.unknownIcon,
    required this.unknownTint,
    required this.unknownBorder,
    required this.info,
    required this.infoTint,
    required this.infoBorder,
  });

  final bool dark;
  final Color background;
  final Color sidebar;
  final Color surface;
  final Color surfaceSubtle;
  final Color surfaceHover;
  final Color border;
  final Color borderSubtle;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentHover;
  final Color accentSoft;
  final Color accentForeground;
  final Color active;
  final Color activeIcon;
  final Color activeTint;
  final Color activeBorder;
  final Color protected;
  final Color protectedIcon;
  final Color protectedTint;
  final Color protectedBorder;
  final Color warning;
  final Color warningIcon;
  final Color warningTint;
  final Color warningBorder;
  final Color unknown;
  final Color unknownIcon;
  final Color unknownTint;
  final Color unknownBorder;
  final Color info;
  final Color infoTint;
  final Color infoBorder;

  static const McwColors light = McwColors(
    dark: false,
    background: Color(0xFFF5F6F8),
    sidebar: Color(0xFFF0F2F5),
    surface: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF1F3F6),
    surfaceHover: Color(0xFFE7EAEF),
    border: Color(0xFFDFE3E8),
    borderSubtle: Color(0xFFECEFF3),
    textPrimary: Color(0xFF202632),
    textSecondary: Color(0xFF525C6A),
    textMuted: Color(0xFF646E7C),
    accent: Color(0xFF1D6F5B),
    accentHover: Color(0xFF185E4D),
    accentSoft: Color(0xFFE6F2EE),
    accentForeground: Color(0xFFFFFFFF),
    active: Color(0xFFB92E2E),
    activeIcon: Color(0xFFDC4545),
    activeTint: Color(0xFFFCECEC),
    activeBorder: Color(0xFFF2C8C8),
    protected: Color(0xFF1B7653),
    protectedIcon: Color(0xFF25966B),
    protectedTint: Color(0xFFE6F4EE),
    protectedBorder: Color(0xFFBEE0D1),
    warning: Color(0xFF8C6010),
    warningIcon: Color(0xFFD49A28),
    warningTint: Color(0xFFFCF3DC),
    warningBorder: Color(0xFFEBDCAB),
    unknown: Color(0xFF4D5B6E),
    unknownIcon: Color(0xFF64748B),
    unknownTint: Color(0xFFEEF1F5),
    unknownBorder: Color(0xFFD8DEE6),
    info: Color(0xFF1F5FA6),
    infoTint: Color(0xFFEAF2FB),
    infoBorder: Color(0xFFC8DCF2),
  );

  static const McwColors darkPalette = McwColors(
    dark: true,
    background: Color(0xFF111318),
    sidebar: Color(0xFF15181F),
    surface: Color(0xFF1B1E25),
    surfaceSubtle: Color(0xFF22262F),
    surfaceHover: Color(0xFF2B303B),
    border: Color(0xFF30343D),
    borderSubtle: Color(0xFF252932),
    textPrimary: Color(0xFFE5E7EB),
    textSecondary: Color(0xFFA0A7B4),
    textMuted: Color(0xFF808896),
    accent: Color(0xFF3CB58A),
    accentHover: Color(0xFF4AC498),
    accentSoft: Color(0xFF183129),
    accentForeground: Color(0xFF0C1A15),
    active: Color(0xFFF57C7C),
    activeIcon: Color(0xFFEC5B5B),
    activeTint: Color(0xFF351D20),
    activeBorder: Color(0xFF5C2D31),
    protected: Color(0xFF52CC9A),
    protectedIcon: Color(0xFF33B27E),
    protectedTint: Color(0xFF162F26),
    protectedBorder: Color(0xFF285343),
    warning: Color(0xFFEDC05A),
    warningIcon: Color(0xFFDDA635),
    warningTint: Color(0xFF322713),
    warningBorder: Color(0xFF57441F),
    unknown: Color(0xFF9EAAB9),
    unknownIcon: Color(0xFF7B889B),
    unknownTint: Color(0xFF232832),
    unknownBorder: Color(0xFF343B47),
    info: Color(0xFF7BB3F0),
    infoTint: Color(0xFF182536),
    infoBorder: Color(0xFF284160),
  );

  static McwColors of(BuildContext context) =>
      Theme.of(context).extension<McwColors>() ??
      (Theme.of(context).brightness == Brightness.dark ? darkPalette : light);

  static String? get _fontFamily => Platform.isWindows ? 'Segoe UI' : null;

  (Color fg, Color icon, Color bg, Color border) toneColors(McwStatusTone tone) => switch (tone) {
    McwStatusTone.active => (active, activeIcon, activeTint, activeBorder),
    McwStatusTone.protected => (protected, protectedIcon, protectedTint, protectedBorder),
    McwStatusTone.warning => (warning, warningIcon, warningTint, warningBorder),
    McwStatusTone.unknown => (unknown, unknownIcon, unknownTint, unknownBorder),
    McwStatusTone.info => (info, info, infoTint, infoBorder),
  };

  TextStyle get pageTitle => TextStyle(
    fontFamily: _fontFamily,
    fontSize: 22,
    height: 1.25,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    color: textPrimary,
  );

  TextStyle get sectionTitle => TextStyle(
    fontFamily: _fontFamily,
    fontSize: 15,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: textPrimary,
  );

  TextStyle get cardTitle => TextStyle(
    fontFamily: _fontFamily,
    fontSize: 14,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: textPrimary,
  );

  TextStyle get body => TextStyle(
    fontFamily: _fontFamily,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w400,
    color: textPrimary,
  );

  TextStyle get bodyStrong => TextStyle(
    fontFamily: _fontFamily,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w600,
    color: textPrimary,
  );

  TextStyle get secondary => TextStyle(
    fontFamily: _fontFamily,
    fontSize: 12,
    height: 1.35,
    fontWeight: FontWeight.w400,
    color: textSecondary,
  );

  TextStyle get caption => TextStyle(
    fontFamily: _fontFamily,
    fontSize: 11,
    height: 1.25,
    fontWeight: FontWeight.w500,
    color: textMuted,
  );

  TextStyle get numeric => TextStyle(
    fontFamily: _fontFamily,
    fontSize: 12,
    height: 1.3,
    fontWeight: FontWeight.w500,
    fontFeatures: kTabularFigures,
    color: textSecondary,
  );

  @override
  McwColors copyWith({bool? dark}) => dark == null ? this : (dark ? darkPalette : light);

  @override
  McwColors lerp(ThemeExtension<McwColors>? other, double t) =>
      other is! McwColors ? this : (t < 0.5 ? this : other);
}

/// Builds the complete desktop-oriented [ThemeData] for MicCamWatch.
ThemeData buildMcwTheme(bool dark) {
  final c = dark ? McwColors.darkPalette : McwColors.light;
  final fontFamily = Platform.isWindows ? 'Segoe UI' : null;
  final colorScheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: c.accent,
    onPrimary: c.accentForeground,
    primaryContainer: c.accentSoft,
    onPrimaryContainer: c.accent,
    secondary: c.textSecondary,
    onSecondary: c.surface,
    secondaryContainer: c.surfaceSubtle,
    onSecondaryContainer: c.textPrimary,
    error: c.active,
    onError: Colors.white,
    errorContainer: c.activeTint,
    onErrorContainer: c.active,
    surface: c.surface,
    onSurface: c.textPrimary,
    onSurfaceVariant: c.textSecondary,
    outline: c.border,
    outlineVariant: c.borderSubtle,
  );

  final textTheme = TextTheme(
    headlineSmall: c.pageTitle.copyWith(fontFamily: fontFamily),
    titleLarge: c.sectionTitle.copyWith(fontSize: 16, fontFamily: fontFamily),
    titleMedium: c.sectionTitle.copyWith(fontFamily: fontFamily),
    titleSmall: c.cardTitle.copyWith(fontFamily: fontFamily),
    bodyLarge: c.body.copyWith(fontSize: 14, fontFamily: fontFamily),
    bodyMedium: c.body.copyWith(fontFamily: fontFamily),
    bodySmall: c.secondary.copyWith(fontFamily: fontFamily),
    labelLarge: TextStyle(
      fontFamily: fontFamily,
      fontSize: 13,
      height: 1.2,
      fontWeight: FontWeight.w500,
      color: c.textPrimary,
    ),
    labelMedium: TextStyle(
      fontFamily: fontFamily,
      fontSize: 12,
      height: 1.2,
      fontWeight: FontWeight.w500,
      color: c.textSecondary,
    ),
    labelSmall: c.caption.copyWith(fontFamily: fontFamily),
  );

  final controlShape = RoundedRectangleBorder(borderRadius: McwRadius.controlBorder);
  final buttonTextStyle = WidgetStatePropertyAll<TextStyle>(
    TextStyle(
      fontFamily: fontFamily,
      fontSize: 13,
      height: 1.15,
      fontWeight: FontWeight.w500,
    ),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: fontFamily,
    visualDensity: VisualDensity.compact,
    colorScheme: colorScheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: c.background,
    cardColor: c.surface,
    dividerColor: c.borderSubtle,
    splashFactory: NoSplash.splashFactory,
    focusColor: c.accent.withValues(alpha: dark ? 0.24 : 0.16),
    hoverColor: c.surfaceHover.withValues(alpha: 0.7),
    highlightColor: Colors.transparent,
    extensions: [c],
    dividerTheme: DividerThemeData(color: c.borderSubtle, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: McwRadius.panelBorder,
        side: BorderSide(color: c.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, McwSize.buttonStandardHeight)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: buttonTextStyle,
        iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.surfaceSubtle;
          if (states.contains(WidgetState.hovered)) return c.accentHover;
          return c.accent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.textMuted;
          return c.accentForeground;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: c.textPrimary, width: 1.5);
          }
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: c.border);
          }
          return BorderSide.none;
        }),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, McwSize.buttonStandardHeight)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: buttonTextStyle,
        iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered)) return c.surfaceHover;
          if (states.contains(WidgetState.disabled)) return Colors.transparent;
          return c.surface;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.textMuted;
          return c.textPrimary;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: c.accent, width: 1.5);
          }
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: c.borderSubtle);
          }
          return BorderSide(color: c.border);
        }),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, McwSize.buttonCompactHeight)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: buttonTextStyle,
        iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.textMuted;
          return c.textSecondary;
        }),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered)) return c.surfaceHover;
          if (states.contains(WidgetState.focused)) return c.accentSoft;
          return Colors.transparent;
        }),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(30, 30)),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(5)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: WidgetStatePropertyAll(controlShape),
        iconSize: const WidgetStatePropertyAll(McwSize.iconLg),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.textMuted;
          return c.textSecondary;
        }),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered)) return c.surfaceHover;
          return Colors.transparent;
        }),
      ),
    ),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      shape: controlShape,
      elevation: 0,
      pressElevation: 0,
      backgroundColor: c.surface,
      selectedColor: c.accentSoft,
      disabledColor: c.surfaceSubtle,
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: c.accent, width: 1.5);
        }
        if (states.contains(WidgetState.selected)) {
          return BorderSide(color: c.accent.withValues(alpha: dark ? 0.55 : 0.45));
        }
        return BorderSide(color: c.border);
      }),
      labelStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        height: 1.2,
        fontWeight: FontWeight.w500,
        color: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.textMuted;
          if (states.contains(WidgetState.selected)) return c.accent;
          return c.textSecondary;
        }),
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        height: 1.2,
        fontWeight: FontWeight.w500,
        color: c.accent,
      ),
      iconTheme: IconThemeData(size: 14, color: c.textSecondary),
    ),
    switchTheme: SwitchThemeData(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return c.border;
      }),
      trackOutlineWidth: const WidgetStatePropertyAll(1),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return c.surfaceSubtle;
        if (states.contains(WidgetState.selected)) return c.accent;
        return c.surfaceHover;
      }),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return c.textMuted;
        if (states.contains(WidgetState.selected)) return c.accentForeground;
        return c.textSecondary;
      }),
    ),
    listTileTheme: ListTileThemeData(
      dense: true,
      visualDensity: VisualDensity.compact,
      minVerticalPadding: 4,
      contentPadding: EdgeInsets.zero,
      titleTextStyle: c.body.copyWith(fontFamily: fontFamily),
      subtitleTextStyle: c.secondary.copyWith(fontFamily: fontFamily),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: c.surface,
      constraints: const BoxConstraints(minHeight: McwSize.inputHeight),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      hintStyle: c.secondary.copyWith(color: c.textMuted, fontFamily: fontFamily),
      labelStyle: c.secondary.copyWith(fontFamily: fontFamily),
      prefixIconColor: c.textMuted,
      border: OutlineInputBorder(
        borderRadius: McwRadius.controlBorder,
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: McwRadius.controlBorder,
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: McwRadius.controlBorder,
        borderSide: BorderSide(color: c.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: McwRadius.controlBorder,
        borderSide: BorderSide(color: c.active),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: McwRadius.controlBorder,
        borderSide: BorderSide(color: c.active, width: 1.5),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surface,
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: dark ? 0.45 : 0.14),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: McwRadius.panelBorder,
        side: BorderSide(color: c.border),
      ),
      textStyle: c.body.copyWith(fontFamily: fontFamily),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(4),
        shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: dark ? 0.45 : 0.14)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
          borderRadius: McwRadius.panelBorder,
          side: BorderSide(color: c.border),
        )),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 4)),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 30)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
        textStyle: WidgetStatePropertyAll(c.body.copyWith(fontFamily: fontFamily)),
        foregroundColor: WidgetStatePropertyAll(c.textPrimary),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: dark ? 0.5 : 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: McwRadius.dialogBorder,
        side: BorderSide(color: c.border),
      ),
      titleTextStyle: c.sectionTitle.copyWith(fontSize: 16, fontFamily: fontFamily),
      contentTextStyle: c.body.copyWith(color: c.textSecondary, fontFamily: fontFamily),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? const Color(0xFF282D38) : const Color(0xFF202632),
      contentTextStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12.5,
        color: Colors.white,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: McwRadius.controlBorder),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 450),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2B303B) : const Color(0xFF202632),
        borderRadius: BorderRadius.circular(McwRadius.xs),
      ),
      textStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: 11.5,
        color: Colors.white,
      ),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: c.textSecondary,
      collapsedIconColor: c.textSecondary,
      textColor: c.textPrimary,
      collapsedTextColor: c.textPrimary,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.accent,
      linearTrackColor: c.surfaceSubtle,
      linearMinHeight: 2,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) return c.textMuted;
        return c.border;
      }),
    ),
  );
}
