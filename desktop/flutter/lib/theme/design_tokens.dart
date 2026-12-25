import 'package:flutter/material.dart';

/// Centralized spacing scale anchored on a 4 px desktop grid.
abstract final class McwSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  static const double pagePadding = 20;
  static const double pagePaddingCompact = 12;
  static const double panelPadding = 14;
  static const double panelPaddingCompact = 12;
  static const double sectionGap = 16;
  static const double cardGap = 12;
  static const double rowGap = 8;
}

/// Centralized border radii (strictly restrained, never mobile pills).
abstract final class McwRadius {
  static const double xs = 4;
  static const double control = 6;
  static const double panel = 8;
  static const double dialog = 10;

  static BorderRadius get controlBorder => BorderRadius.circular(control);
  static BorderRadius get panelBorder => BorderRadius.circular(panel);
  static BorderRadius get dialogBorder => BorderRadius.circular(dialog);
  static BorderRadius get badgeBorder => BorderRadius.circular(xs);
}

/// Desktop control dimensions in logical pixels.
abstract final class McwSize {
  static const double buttonCompactHeight = 28;
  static const double buttonStandardHeight = 32;
  static const double buttonPrimaryHeight = 34;
  static const double inputHeight = 32;
  static const double navItemHeight = 34;
  static const double sidebarWidth = 204;
  static const double sidebarCompactWidth = 58;
  static const double sidebarBreakpoint = 680;
  static const double resourceIconTile = 34;
  static const double iconSm = 15;
  static const double iconMd = 16;
  static const double iconLg = 18;
  static const double brandIcon = 22;
  static const double maxContentWidth = 1020;
  static const double twoColumnBreakpoint = 560;
}

/// Minimal transition durations (no perpetual animations).
abstract final class McwDuration {
  static const Duration fast = Duration(milliseconds: 90);
  static const Duration none = Duration.zero;
}

/// Shared tabular figure feature for PIDs, durations, timestamps, and counters.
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

/// Formats an elapsed duration compactly for desktop rows.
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
