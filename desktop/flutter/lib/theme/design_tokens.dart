import 'package:flutter/material.dart';

/// Build identifier supplied at compile time via `--dart-define=MCW_BUILD_LABEL=...`.
const String kBuildLabel = String.fromEnvironment('MCW_BUILD_LABEL');

/// Git commit hash supplied at compile time via `--dart-define=MCW_GIT_COMMIT=...`.
const String kBuildCommit = String.fromEnvironment('MCW_GIT_COMMIT');

/// Centralized spacing scale aligned with Octelyo-grade desktop proportions.
abstract final class McwSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  static const double pagePadding = 24;
  static const double pagePaddingCompact = 14;
  static const double cardPadding = 18;
  static const double cardCompactPadding = 14;
  static const double sectionGap = 18;
  static const double cardGap = 14;
  static const double rowGap = 8;
}

/// Border radii matching Octelyo's refined desktop geometry.
abstract final class McwRadius {
  static const double sm = 6;
  static const double chip = 7;
  static const double control = 8;
  static const double cardCompact = 10;
  static const double card = 12;
  static const double dialog = 12;
  static const double pill = 999;

  static BorderRadius get smBorder => BorderRadius.circular(sm);
  static BorderRadius get chipBorder => BorderRadius.circular(chip);
  static BorderRadius get controlBorder => BorderRadius.circular(control);
  static BorderRadius get cardCompactBorder => BorderRadius.circular(cardCompact);
  static BorderRadius get cardBorder => BorderRadius.circular(card);
  static BorderRadius get dialogBorder => BorderRadius.circular(dialog);
  static BorderRadius get pillBorder => BorderRadius.circular(pill);
}

/// Comfortable desktop control dimensions (never flattened tags or mobile bubbles).
abstract final class McwSize {
  static const double titleBarHeight = 40;
  static const double winControlWidth = 42;
  static const double buttonPrimaryHeight = 36;
  static const double buttonStandardHeight = 34;
  static const double buttonChipHeight = 30;
  static const double inputHeight = 36;
  static const double navItemHeight = 40;
  static const double historyRowMinHeight = 42;
  static const double sidebarWidth = 240;
  static const double sidebarCompactWidth = 68;
  static const double sidebarBreakpoint = 860;
  static const double resourceIconTile = 40;
  static const double iconSm = 15;
  static const double iconMd = 17;
  static const double iconLg = 18;
  static const double brandIcon = 20;
  static const double maxContentWidth = 1140;
  static const double twoColumnBreakpoint = 620;
}

/// Minimal transition durations (no perpetual animations).
abstract final class McwDuration {
  static const Duration fast = Duration(milliseconds: 90);
  static const Duration none = Duration.zero;
}

/// Opt-in tabular numerals only where column alignment adds real clarity
/// (durations, PIDs, counters, clock/table timestamps).
const List<FontFeature> kTabularFigures = <FontFeature>[
  FontFeature.tabularFigures(),
];

/// Canonical semantic states (always paired with icon + text label).
enum McwStatusTone {
  active,
  protected,
  warning,
  unknown,
  info,
}

/// Formats an elapsed duration compactly for live cards and tables.
String formatElapsedDuration(DateTime startedAt, DateTime now) {
  final elapsed = now.toUtc().difference(startedAt.toUtc());
  if (elapsed.isNegative) return '0:00';
  final totalSeconds = elapsed.inSeconds;
  if (totalSeconds < 60) {
    return '0:${totalSeconds.toString().padLeft(2, '0')}';
  }
  final totalMinutes = elapsed.inMinutes;
  final seconds = totalSeconds % 60;
  if (totalMinutes < 60) {
    return '$totalMinutes:${seconds.toString().padLeft(2, '0')}';
  }
  final hours = elapsed.inHours;
  final minutes = totalMinutes % 60;
  return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
}

/// Formats an ISO timestamp as a clean localized date/time string.
String formatLocalDateTime(BuildContext context, DateTime dateTime) {
  final local = dateTime.toLocal();
  final material = MaterialLocalizations.of(context);
  final date = material.formatCompactDate(local);
  final time = material.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '$date · $time';
}
