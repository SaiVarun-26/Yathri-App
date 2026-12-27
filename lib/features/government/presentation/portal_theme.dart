import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/area_traffic.dart';
import '../domain/data_source.dart';

/// Neutral, dense look for the Government portal. The only strong colour on
/// screen is the data itself.
abstract final class PortalColors {
  static const canvas = Color(0xFFF3F4F1);
  static const surface = Color(0xFFFFFFFF);
  static const line = Color(0xFFDADED6);
  static const hover = Color(0xFFEEF1EB);
  static const ink = AppColors.ink;
  static const inkMuted = Color(0xFF5A6456);
  static const accent = AppColors.forest;
  static const bar = Color(0xFF9DB3A1);

  /// Traffic density, low to high. One hue family, light to dark, so it
  /// still reads in greyscale and for colour-blind viewers.
  static const _ramp = [
    Color(0xFFF7C98B),
    Color(0xFFEE9A4D),
    Color(0xFFD9622B),
    Color(0xFFAE2F1B),
    Color(0xFF74120F),
  ];

  static Color density(double t) {
    final x = t.clamp(0.0, 1.0) * (_ramp.length - 1);
    final i = x.floor().clamp(0, _ramp.length - 2);
    return Color.lerp(_ramp[i], _ramp[i + 1], x - i)!;
  }

  static const densityGradient = LinearGradient(colors: _ramp);

  static Color congestion(CongestionLevel? level) => switch (level) {
        null => inkMuted,
        CongestionLevel.free => const Color(0xFF2F7D4F),
        CongestionLevel.moderate => const Color(0xFFB07A12),
        CongestionLevel.heavy => const Color(0xFFC4562B),
        CongestionLevel.severe => const Color(0xFF9B1C1C),
      };

  static Color live(LiveStatus status) => switch (status) {
        LiveStatus.connected => const Color(0xFF2F7D4F),
        LiveStatus.connecting || LiveStatus.waiting => const Color(0xFFD69A1E),
        LiveStatus.offline || LiveStatus.refused => const Color(0xFFB3261E),
      };
}

abstract final class PortalTheme {
  static const _radius = BorderRadius.all(Radius.circular(4));

  static ThemeData get data {
    final base = AppTheme.light;
    final text = base.textTheme;
    return base.copyWith(
      scaffoldBackgroundColor: PortalColors.canvas,
      visualDensity: VisualDensity.compact,
      dividerColor: PortalColors.line,
      dividerTheme: const DividerThemeData(color: PortalColors.line, space: 1, thickness: 1),
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(fontSize: 22, letterSpacing: -0.3),
        titleLarge: text.titleLarge?.copyWith(fontSize: 17, letterSpacing: -0.1),
        titleMedium: text.titleMedium?.copyWith(fontSize: 14),
        bodyLarge: text.bodyLarge?.copyWith(fontSize: 14),
        bodyMedium: text.bodyMedium?.copyWith(fontSize: 13),
        bodySmall: text.bodySmall?.copyWith(fontSize: 12, color: PortalColors.inkMuted),
        labelLarge: text.labelLarge?.copyWith(fontSize: 13),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: PortalColors.surface,
        foregroundColor: PortalColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 16,
        shape: Border(bottom: BorderSide(color: PortalColors.line)),
      ),
      cardTheme: const CardThemeData(
        color: PortalColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: _radius, side: BorderSide(color: PortalColors.line)),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: PortalColors.surface,
        border: OutlineInputBorder(borderRadius: _radius, borderSide: BorderSide(color: PortalColors.line)),
        enabledBorder: OutlineInputBorder(borderRadius: _radius, borderSide: BorderSide(color: PortalColors.line)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PortalColors.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          shape: const RoundedRectangleBorder(borderRadius: _radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: PortalColors.accent,
          minimumSize: const Size(0, 44),
          side: const BorderSide(color: PortalColors.line),
          shape: const RoundedRectangleBorder(borderRadius: _radius),
        ),
      ),
      tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 300)),
    );
  }
}
