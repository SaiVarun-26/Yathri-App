import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  /// Digits of one width, so that figures line up and do not jump as they
  /// change.
  static const figures = [FontFeature.tabularFigures()];

  static final ThemeData light = _light();

  static ThemeData _light() {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.accent).copyWith(
      primary: AppColors.accent,
      onPrimary: AppColors.surface,
      primaryContainer: AppColors.accentSoft,
      onPrimaryContainer: AppColors.accentDeep,
      secondary: AppColors.accent,
      onSecondary: AppColors.surface,
      secondaryContainer: AppColors.accentSoft,
      onSecondaryContainer: AppColors.accentDeep,
      tertiary: AppColors.gold,
      tertiaryContainer: AppColors.goldSoft,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.muted,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.surface,
      surfaceContainer: AppColors.surface,
      surfaceContainerHigh: AppColors.surface,
      surfaceContainerHighest: AppColors.well,
      surfaceTint: Colors.transparent,
      outline: AppColors.faint,
      outlineVariant: AppColors.line,
      error: AppColors.danger,
    );

    TextStyle style(double size, FontWeight weight, {double spacing = 0, double height = 1.4, Color color = AppColors.ink}) =>
        TextStyle(fontFamily: 'Inter', fontSize: size, fontWeight: weight, letterSpacing: spacing, height: height, color: color);

    final text = TextTheme(
      displaySmall: style(36, FontWeight.w600, spacing: -1.1, height: 1.1).copyWith(fontFeatures: figures),
      headlineLarge: style(30, FontWeight.w600, spacing: -0.8, height: 1.18),
      headlineMedium: style(26, FontWeight.w600, spacing: -0.6, height: 1.2),
      headlineSmall: style(21, FontWeight.w600, spacing: -0.4, height: 1.25).copyWith(fontFeatures: figures),
      titleLarge: style(17, FontWeight.w600, spacing: -0.2, height: 1.3),
      titleMedium: style(15, FontWeight.w600, spacing: -0.1, height: 1.35),
      titleSmall: style(15, FontWeight.w500, spacing: -0.1, height: 1.35),
      bodyLarge: style(16, FontWeight.w400, height: 1.5),
      bodyMedium: style(15, FontWeight.w400, height: 1.45),
      bodySmall: style(13, FontWeight.w400, color: AppColors.muted),
      labelLarge: style(15, FontWeight.w600, spacing: -0.1, height: 1.2),
      labelMedium: style(13, FontWeight.w500, height: 1.2),
      labelSmall: style(12, FontWeight.w500, height: 1.2, color: AppColors.muted),
    );

    final round = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gaps.radiusSmall));
    OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Gaps.radiusSmall),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.canvas,
      textTheme: text,
      dividerColor: AppColors.line,
      dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
      iconTheme: const IconThemeData(color: AppColors.ink, size: 24),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppColors.ink,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.accentSoft,
        elevation: 0,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith((states) =>
            IconThemeData(size: 23, color: states.contains(WidgetState.selected) ? AppColors.accent : AppColors.muted)),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => text.labelSmall?.copyWith(
              color: states.contains(WidgetState.selected) ? AppColors.accent : AppColors.muted,
              fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
            )),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.accentSoft,
        selectedIconTheme: const IconThemeData(size: 23, color: AppColors.accent),
        unselectedIconTheme: const IconThemeData(size: 23, color: AppColors.muted),
        selectedLabelTextStyle: text.labelSmall?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w600),
        unselectedLabelTextStyle: text.labelSmall,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.surface,
          disabledBackgroundColor: AppColors.well,
          disabledForegroundColor: AppColors.muted,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: text.labelLarge,
          shape: round,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.ink,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          side: const BorderSide(color: AppColors.line),
          textStyle: text.labelLarge,
          shape: round,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accent,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: text.labelLarge,
          shape: round,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.muted,
          selectedForegroundColor: AppColors.accent,
          selectedBackgroundColor: AppColors.accentSoft,
          side: const BorderSide(color: AppColors.line),
          textStyle: text.labelMedium,
          minimumSize: const Size(0, 44),
          shape: round,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.accentSoft,
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        showCheckmark: false,
        labelStyle: text.labelMedium?.copyWith(
          color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.accent : AppColors.ink),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        hintStyle: text.bodyMedium?.copyWith(color: AppColors.muted),
        labelStyle: text.bodyMedium?.copyWith(color: AppColors.muted),
        helperStyle: text.bodySmall,
        helperMaxLines: 2,
        border: field(AppColors.line),
        enabledBorder: field(AppColors.line),
        focusedBorder: field(AppColors.accent, 1.5),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: AppColors.line,
        dragHandleSize: Size(36, 4),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.muted),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        actionTextColor: const Color(0xFFB9D6BF),
        contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.surface),
        elevation: 0,
        shape: round,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.accent,
        linearTrackColor: AppColors.well,
        circularTrackColor: Colors.transparent,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? AppColors.surface : AppColors.muted),
        trackColor:
            WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.accent : AppColors.well),
        trackOutlineColor:
            WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.accent : AppColors.faint),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(backgroundColor: AppColors.canvas),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
    );
  }
}
