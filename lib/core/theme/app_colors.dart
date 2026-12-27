import 'package:flutter/material.dart';

/// The citizen app's palette: quiet neutrals, and the green of the FlowAtlas
/// mark as the one accent. Gold is only for things that have been earned.
abstract final class AppColors {
  /// Behind everything.
  static const canvas = Color(0xFFF6F7F5);

  /// Panels, bars and sheets.
  static const surface = Color(0xFFFFFFFF);

  /// Fills inside a panel: icon tiles, fields and tracks.
  static const well = Color(0xFFEFF1EE);
  static const line = Color(0xFFE2E5E0);

  static const ink = Color(0xFF161B17);
  static const muted = Color(0xFF5B635C);

  /// Icons that only decorate. Too light for words.
  static const faint = Color(0xFF9AA19B);

  static const accent = Color(0xFF2F5D3A);
  static const accentDeep = Color(0xFF1F4029);
  static const accentSoft = Color(0xFFE3ECE4);

  static const gold = Color(0xFFC9A24A);
  static const goldSoft = Color(0xFFF8F1DF);
  static const goldText = Color(0xFF7A5C14);

  static const warningText = Color(0xFF8A4B12);
  static const warningSoft = Color(0xFFFBF1E6);
  static const danger = Color(0xFFB3372A);
}

/// Distances between things, in steps of 4.
abstract final class Gaps {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// Between the content and the sides of the screen.
  static const page = 20.0;

  /// Corner radius of panels, and of fields and buttons.
  static const radius = 16.0;
  static const radiusSmall = 12.0;
}

/// How long things take to move.
abstract final class Motion {
  static const quick = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 500);
  static const curve = Curves.easeOutCubic;
}
