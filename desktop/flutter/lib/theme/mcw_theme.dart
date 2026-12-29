import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'design_tokens.dart';

/// Rich, layered desktop palette with MicCamWatch's privacy emerald identity
/// and Octelyo-grade navy-slate/cool-slate surface hierarchy (WCAG AA tuned).
@immutable
class McwColors extends ThemeExtension<McwColors> {
  const McwColors({
    required this.dark,
    required this.background,
    required this.titleBar,
    required this.sidebar,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.controlBg,
    required this.controlHover,
    required this.navHover,
    required this.border,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.disabledText,
    required this.accent,
    required this.accentHover,
    required this.accentText,
    required this.accentTint,
    required this.accentForeground,
    required this.secondaryAccent,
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
    required this.closeHover,
    required this.overlayBackdrop,
  });

  final bool dark;
  final Color background;
  final Color titleBar;
  final Color sidebar;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceSubtle;
  final Color controlBg;
  final Color controlHover;
  final Color navHover;
  final Color border;
  final Color borderSubtle;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color disabledText;
  final Color accent;
  final Color accentHover;
  final Color accentText;
  final Color accentTint;
  final Color accentForeground;
  final Color secondaryAccent;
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
  final Color closeHover;
  final Color overlayBackdrop;

  static const McwColors light = McwColors(
    dark: false,
    background: Color(0xFFF5F7FA),
    titleBar: Color(0xFFFFFFFF),
    sidebar: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF8FAFC),
    surfaceSubtle: Color(0xFFF1F5F9),
    controlBg: Color(0xFFF1F5F9),
    controlHover: Color(0xFFE2E8F0),
    navHover: Color(0xFFEEF2F7),
    border: Color(0xFFD8E0EB),
    borderSubtle: Color(0xFFE8EDF4),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textMuted: Color(0xFF526277),
    disabledText: Color(0xFF94A3B8),
    accent: Color(0xFF059669),
    accentHover: Color(0xFF047857),
    accentText: Color(0xFF047857),
    accentTint: Color(0x1A10B981),
    accentForeground: Color(0xFFFFFFFF),
    secondaryAccent: Color(0xFF0F766E),
    active: Color(0xFFDC2626),
    activeIcon: Color(0xFFDC2626),
    activeTint: Color(0x14DC2626),
    activeBorder: Color(0x52DC2626),
    protected: Color(0xFF15803D),
    protectedIcon: Color(0xFF16A34A),
    protectedTint: Color(0x1615803D),
    protectedBorder: Color(0x4715803D),
    warning: Color(0xFFB45309),
    warningIcon: Color(0xFFD97706),
    warningTint: Color(0x18B45309),
    warningBorder: Color(0x52D97706),
    unknown: Color(0xFF475569),
    unknownIcon: Color(0xFF64748B),
    unknownTint: Color(0x12475569),
    unknownBorder: Color(0xFFD8E0EB),
    info: Color(0xFF0369A1),
    infoTint: Color(0x160369A1),
    infoBorder: Color(0x470369A1),
    closeHover: Color(0xFFE11D48),
    overlayBackdrop: Color(0x660F172A),
  );

  static const McwColors darkPalette = McwColors(
    dark: true,
    background: Color(0xFF0F172A),
    titleBar: Color(0xFF0B1221),
    sidebar: Color(0xFF0B1221),
    surface: Color(0xFF151F33),
    surfaceElevated: Color(0xFF1C2942),
    surfaceSubtle: Color(0xFF111A2C),
    controlBg: Color(0xFF1A263D),
    controlHover: Color(0xFF233351),
    navHover: Color(0xFF1B2740),
    border: Color(0xFF26344E),
    borderSubtle: Color(0xFF1E2B42),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFAEBFD4),
    textMuted: Color(0xFF8FA3BD),
    disabledText: Color(0xFF64748B),
    accent: Color(0xFF10B981),
    accentHover: Color(0xFF34D399),
    accentText: Color(0xFF6EE7B7),
    accentTint: Color(0x2410B981),
    accentForeground: Color(0xFF0B1221),
    secondaryAccent: Color(0xFF14B8A6),
    active: Color(0xFFF87171),
    activeIcon: Color(0xFFF87171),
    activeTint: Color(0x1FF87171),
    activeBorder: Color(0x5CF87171),
    protected: Color(0xFF34D399),
    protectedIcon: Color(0xFF34D399),
    protectedTint: Color(0x1F34D399),
    protectedBorder: Color(0x4D34D399),
    warning: Color(0xFFFBBF24),
    warningIcon: Color(0xFFFBBF24),
    warningTint: Color(0x1FFBBF24),
    warningBorder: Color(0x5CFBBF24),
    unknown: Color(0xFFAEBFD4),
    unknownIcon: Color(0xFF8FA3BD),
    unknownTint: Color(0x1894A3B8),
    unknownBorder: Color(0xFF26344E),
    info: Color(0xFF38BDF8),
    infoTint: Color(0x1F38BDF8),
    infoBorder: Color(0x4D38BDF8),
    closeHover: Color(0xFFE11D48),
    overlayBackdrop: Color(0xB0060B16),
  );

  static McwColors of(BuildContext context) =>
      Theme.of(context).extension<McwColors>() ??
      (Theme.of(context).brightness == Brightness.dark ? darkPalette : light);

  static String? get fontFamily => Platform.isWindows ? 'Segoe UI Variable Text' : null;
  static String? get displayFontFamily =>
      Platform.isWindows ? 'Segoe UI Variable Display' : null;

  // Platform-specific fallback chains keep Latin/Cyrillic-native fonts BEFORE
  // CJK fonts. On macOS, placing PingFang SC / Hiragino Sans ahead of native
  // Cyrillic-capable fonts caused "Русский" to fall back to full-width CJK
  // Cyrillic glyphs ("Р у с с к и й").
  static const List<String> _windowsFontFallbacks = <String>[
    'Segoe UI',
    'Noto Sans',
    'DejaVu Sans',
    'Microsoft YaHei UI',
    'Yu Gothic UI',
    'sans-serif',
  ];
  static const List<String> _macosFontFallbacks = <String>[
    '.AppleSystemUIFont',
    'Helvetica Neue',
    'Arial',
    'Noto Sans',
    'DejaVu Sans',
    'PingFang SC',
    'Hiragino Sans',
    'Apple Symbols',
    'sans-serif',
  ];
  static const List<String> _linuxFontFallbacks = <String>[
    'Noto Sans',
    'DejaVu Sans',
    'Liberation Sans',
    'Ubuntu',
    'Noto Sans CJK SC',
    'Noto Sans CJK JP',
    'sans-serif',
  ];

  static List<String> get fontFallbacks => Platform.isWindows
      ? _windowsFontFallbacks
      : Platform.isMacOS
          ? _macosFontFallbacks
          : _linuxFontFallbacks;

  (Color fg, Color icon, Color bg, Color border) toneColors(McwStatusTone tone) => switch (tone) {
    McwStatusTone.active => (active, activeIcon, activeTint, activeBorder),
    McwStatusTone.protected => (protected, protectedIcon, protectedTint, protectedBorder),
    McwStatusTone.warning => (warning, warningIcon, warningTint, warningBorder),
    McwStatusTone.unknown => (unknown, unknownIcon, unknownTint, unknownBorder),
    McwStatusTone.info => (info, info, infoTint, infoBorder),
  };

  TextStyle _text({
    required double size,
    required FontWeight weight,
    required Color color,
    double height = 1.38,
    double letterSpacing = 0.0,
    bool display = false,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: display ? displayFontFamily : fontFamily,
    fontFamilyFallback: fontFallbacks,
    fontSize: size,
    height: height,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    color: color,
    fontFeatures: tabular ? kTabularFigures : null,
  );

  TextStyle get pageTitle => _text(
    size: 24,
    weight: FontWeight.w600,
    color: textPrimary,
    height: 1.22,
    letterSpacing: -0.35,
    display: true,
  );

  TextStyle get pageSubtitle => _text(
    size: 13,
    weight: FontWeight.w400,
    color: textSecondary,
    height: 1.4,
  );

  TextStyle get sectionTitle => _text(
    size: 15,
    weight: FontWeight.w600,
    color: textPrimary,
    height: 1.3,
    letterSpacing: -0.1,
  );

  TextStyle get cardTitle => _text(
    size: 14,
    weight: FontWeight.w600,
    color: textPrimary,
    height: 1.32,
  );

  TextStyle get heroValue => _text(
    size: 20,
    weight: FontWeight.w600,
    color: textPrimary,
    height: 1.22,
    letterSpacing: -0.25,
    display: true,
  );

  TextStyle get body => _text(
    size: 13,
    weight: FontWeight.w400,
    color: textPrimary,
    height: 1.42,
  );

  TextStyle get bodyStrong => _text(
    size: 13,
    weight: FontWeight.w600,
    color: textPrimary,
    height: 1.38,
  );

  TextStyle get secondary => _text(
    size: 12.5,
    weight: FontWeight.w400,
    color: textSecondary,
    height: 1.4,
  );

  TextStyle get muted => _text(
    size: 11.5,
    weight: FontWeight.w400,
    color: textMuted,
    height: 1.35,
  );

  TextStyle get caption => _text(
    size: 11.5,
    weight: FontWeight.w500,
    color: textMuted,
    height: 1.3,
  );

  TextStyle get sectionLabel => _text(
    size: 11.5,
    weight: FontWeight.w600,
    color: textSecondary,
    height: 1.25,
    letterSpacing: 0.25,
  );

  TextStyle get numeric => _text(
    size: 12,
    weight: FontWeight.w500,
    color: textSecondary,
    height: 1.3,
    tabular: true,
  );

  @override
  McwColors copyWith({bool? dark}) => dark == null ? this : (dark ? darkPalette : light);

  @override
  McwColors lerp(ThemeExtension<McwColors>? other, double t) =>
      other is! McwColors ? this : (t < 0.5 ? this : other);
}

/// Builds the complete Octelyo-grade desktop [ThemeData] for MicCamWatch.
ThemeData buildMcwTheme(bool dark) {
  final c = dark ? McwColors.darkPalette : McwColors.light;
  final family = McwColors.fontFamily;
  final fallbacks = McwColors.fontFallbacks;

  TextStyle base(double size, FontWeight weight, Color color,
      {double height = 1.35, double letterSpacing = 0.0, bool display = false}) =>
      TextStyle(
        fontFamily: display ? McwColors.displayFontFamily : family,
        fontFamilyFallback: fallbacks,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  final colorScheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: c.accent,
    onPrimary: c.accentForeground,
    primaryContainer: c.accentTint,
    onPrimaryContainer: c.accentText,
    secondary: c.secondaryAccent,
    onSecondary: c.accentForeground,
    secondaryContainer: c.controlBg,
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
    headlineSmall: c.pageTitle,
    titleLarge: base(18, FontWeight.w600, c.textPrimary, height: 1.28, letterSpacing: -0.2, display: true),
    titleMedium: c.sectionTitle,
    titleSmall: c.cardTitle,
    bodyLarge: base(13.5, FontWeight.w400, c.textPrimary, height: 1.42),
    bodyMedium: c.body,
    bodySmall: c.secondary,
    labelLarge: base(13, FontWeight.w500, c.textPrimary, height: 1.2),
    labelMedium: base(12.5, FontWeight.w500, c.textSecondary, height: 1.2),
    labelSmall: c.caption,
  );

  final controlShape = RoundedRectangleBorder(borderRadius: McwRadius.controlBorder);
  final primaryTextStyle = WidgetStatePropertyAll<TextStyle>(
    base(13, FontWeight.w600, c.accentForeground, height: 1.15),
  );
  final secondaryTextStyle = WidgetStatePropertyAll<TextStyle>(
    base(12.5, FontWeight.w500, c.textPrimary, height: 1.15),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: family,
    fontFamilyFallback: fallbacks,
    visualDensity: VisualDensity.standard,
    colorScheme: colorScheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: c.background,
    cardColor: c.surface,
    dividerColor: c.borderSubtle,
    splashFactory: NoSplash.splashFactory,
    focusColor: c.accent.withValues(alpha: dark ? 0.25 : 0.16),
    hoverColor: c.navHover,
    highlightColor: Colors.transparent,
    extensions: [c],
    dividerTheme: DividerThemeData(color: c.borderSubtle, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: McwRadius.cardBorder,
        side: BorderSide(color: c.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, McwSize.buttonPrimaryHeight)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: primaryTextStyle,
        iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
        mouseCursor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return c.controlBg;
          }
          if (states.contains(WidgetState.hovered)) return c.accentHover;
          return c.accent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.disabledText;
          return c.accentForeground;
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
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, McwSize.buttonStandardHeight)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: secondaryTextStyle,
        iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
        mouseCursor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.surfaceSubtle;
          if (states.contains(WidgetState.hovered)) return c.controlHover;
          return c.controlBg;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.disabledText;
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
        minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: WidgetStatePropertyAll(
          base(12.5, FontWeight.w500, c.textSecondary, height: 1.15),
        ),
        iconSize: const WidgetStatePropertyAll(McwSize.iconMd),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.disabledText;
          if (states.contains(WidgetState.hovered)) return c.textPrimary;
          return c.textSecondary;
        }),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered)) return c.navHover;
          if (states.contains(WidgetState.focused)) return c.accentTint;
          return Colors.transparent;
        }),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(32, 32)),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: WidgetStatePropertyAll(controlShape),
        iconSize: const WidgetStatePropertyAll(McwSize.iconLg),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.disabledText;
          if (states.contains(WidgetState.hovered)) return c.textPrimary;
          return c.textSecondary;
        }),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered)) return c.navHover;
          return Colors.transparent;
        }),
      ),
    ),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      shape: RoundedRectangleBorder(borderRadius: McwRadius.chipBorder),
      elevation: 0,
      pressElevation: 0,
      backgroundColor: c.controlBg,
      selectedColor: c.accentTint,
      disabledColor: c.surfaceSubtle,
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: c.accent, width: 1.5);
        }
        if (states.contains(WidgetState.selected)) {
          return BorderSide(color: c.accent);
        }
        return BorderSide(color: c.border);
      }),
      labelStyle: TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallbacks,
        fontSize: 12,
        height: 1.15,
        letterSpacing: 0,
        fontWeight: FontWeight.w500,
        color: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return c.disabledText;
          if (states.contains(WidgetState.selected)) return c.accentText;
          return c.textSecondary;
        }),
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallbacks,
        fontSize: 12,
        height: 1.15,
        letterSpacing: 0,
        fontWeight: FontWeight.w600,
        color: c.accentText,
      ),
      iconTheme: IconThemeData(size: 14, color: c.textSecondary),
    ),
    switchTheme: SwitchThemeData(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.zero,
      splashRadius: 0,
      trackOutlineWidth: const WidgetStatePropertyAll(1.5),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return c.borderSubtle;
        if (states.contains(WidgetState.selected)) return c.accent;
        return c.textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return c.surfaceSubtle;
        if (states.contains(WidgetState.selected)) return c.accent;
        return Colors.transparent;
      }),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return c.disabledText;
        if (states.contains(WidgetState.selected)) return c.accentForeground;
        return c.textPrimary;
      }),
      thumbIcon: const WidgetStatePropertyAll(null),
    ),
    listTileTheme: ListTileThemeData(
      dense: true,
      visualDensity: VisualDensity.compact,
      minVerticalPadding: 6,
      contentPadding: EdgeInsets.zero,
      titleTextStyle: c.body.copyWith(fontWeight: FontWeight.w500),
      subtitleTextStyle: c.secondary,
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: c.surfaceSubtle,
      constraints: const BoxConstraints(minHeight: McwSize.inputHeight),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      hintStyle: c.secondary.copyWith(color: c.textMuted),
      labelStyle: c.secondary,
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
      color: c.surfaceElevated,
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: dark ? 0.5 : 0.14),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: McwRadius.cardCompactBorder,
        side: BorderSide(color: c.border),
      ),
      textStyle: c.body,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.surfaceElevated),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(6),
        shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: dark ? 0.5 : 0.14)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
          borderRadius: McwRadius.cardCompactBorder,
          side: BorderSide(color: c.border),
        )),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 4)),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
        textStyle: WidgetStatePropertyAll(c.body),
        foregroundColor: WidgetStatePropertyAll(c.textPrimary),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceElevated,
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: dark ? 0.55 : 0.2),
      shape: RoundedRectangleBorder(
        borderRadius: McwRadius.dialogBorder,
        side: BorderSide(color: c.border),
      ),
      titleTextStyle: base(17, FontWeight.w600, c.textPrimary, height: 1.28, display: true),
      contentTextStyle: c.body.copyWith(color: c.textSecondary),
      actionsPadding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.surfaceElevated,
      contentTextStyle: c.body,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: McwRadius.controlBorder,
        side: BorderSide(color: c.border),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 420),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF0B1221) : const Color(0xFF0F172A),
        borderRadius: McwRadius.smBorder,
        border: Border.all(color: dark ? c.border : Colors.transparent),
      ),
      textStyle: base(11.5, FontWeight.w400, Colors.white, height: 1.25),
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
      thickness: const WidgetStatePropertyAll(7),
      radius: const Radius.circular(4),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) return c.textMuted;
        return c.border;
      }),
    ),
  );
}

/// Desktop clamping scroll physics tuned for macOS trackpad and mouse input.
///
/// Strictly clamps scroll offsets within `[minScrollExtent, maxScrollExtent]`
/// (eliminating Flutter 3.47.8's `_RenderSingleChildViewport.performLayout()`
/// snap-back oscillation at boundaries, `BouncingScrollSimulation`'s unclamped
/// negative top-edge velocity transfer, the 3.5px drag-start deadzone, and
/// exponential carried momentum) while preserving crisp desktop inertial
/// deceleration inside content bounds.
class McwMacOsScrollPhysics extends ClampingScrollPhysics {
  const McwMacOsScrollPhysics({super.parent});

  @override
  McwMacOsScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return McwMacOsScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    final Tolerance tolerance = toleranceFor(position);
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    if (velocity.abs() < tolerance.velocity) {
      return null;
    }
    if (velocity > 0.0 && position.pixels >= position.maxScrollExtent) {
      return null;
    }
    if (velocity < 0.0 && position.pixels <= position.minScrollExtent) {
      return null;
    }
    return FrictionSimulation(
      0.135,
      position.pixels,
      velocity,
      tolerance: tolerance,
      constantDeceleration: 1400.0,
    );
  }
}

/// Centralized desktop scroll behavior for MicCamWatch.
///
/// On macOS, replaces Flutter's default fast-bouncing scroll physics and
/// 3-sample velocity tracker with clamped desktop inertia and least-squares
/// velocity estimation for jitter-free scrolling at top and bottom limits.
/// Windows and Linux inherit [MaterialScrollBehavior] unchanged.
class McwScrollBehavior extends MaterialScrollBehavior {
  const McwScrollBehavior();

  static const ScrollPhysics _macOsDesktopPhysics = McwMacOsScrollPhysics(
    parent: RangeMaintainingScrollPhysics(),
  );

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    if (getPlatform(context) == TargetPlatform.macOS) {
      return _macOsDesktopPhysics;
    }
    return super.getScrollPhysics(context);
  }

  @override
  GestureVelocityTrackerBuilder velocityTrackerBuilder(BuildContext context) {
    if (getPlatform(context) == TargetPlatform.macOS) {
      return (PointerEvent event) => VelocityTracker.withKind(event.kind);
    }
    return super.velocityTrackerBuilder(context);
  }
}
