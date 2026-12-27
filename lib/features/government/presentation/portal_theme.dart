import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/area_traffic.dart';
import '../domain/data_source.dart';

/// Almost monochrome. Colour appears only where it means something: how heavy
/// traffic is, what state the feed is in, and what is selected.
abstract final class PortalColors {
  static const canvas = Color(0xFFF6F7F9);
  static const surface = Color(0xFFFFFFFF);
  static const line = Color(0xFFE5E7EB);
  static const ink = Color(0xFF111827);
  static const inkMuted = Color(0xFF6B7280);
  static const accent = Color(0xFF2563EB);

  /// Bars and lines that only carry a quantity.
  static const mark = Color(0xFF9CA3AF);

  static const green = Color(0xFF16A34A);
  static const yellow = Color(0xFFEAB308);
  static const orange = Color(0xFFF97316);
  static const red = Color(0xFFDC2626);

  /// Traffic density, low to high.
  static const _ramp = [green, yellow, orange, red];

  static Color density(double t) {
    final x = t.clamp(0.0, 1.0) * (_ramp.length - 1);
    final i = x.floor().clamp(0, _ramp.length - 2);
    return Color.lerp(_ramp[i], _ramp[i + 1], x - i)!;
  }

  /// One hue for plain quantities, light to dark.
  static Color quantity(double t) => Color.lerp(const Color(0xFFEAF0FE), const Color(0xFF1E40AF), t.clamp(0.0, 1.0))!;

  static Color congestion(CongestionLevel? level) => switch (level) {
        null => mark,
        CongestionLevel.free => green,
        CongestionLevel.moderate => yellow,
        CongestionLevel.heavy => orange,
        CongestionLevel.severe => red,
      };

  static Color live(LiveStatus status) => switch (status) {
        LiveStatus.connected => green,
        LiveStatus.connecting || LiveStatus.waiting => yellow,
        LiveStatus.offline || LiveStatus.refused => red,
      };
}

/// Everything sits on an 8 px grid. [half] is only for a mark and its label.
abstract final class Gap {
  static const half = 4.0;
  static const x1 = 8.0;
  static const x2 = 16.0;
  static const x3 = 24.0;
  static const x4 = 32.0;
}

/// How things move. Nothing moves for people who asked their device for less.
abstract final class Motion {
  static const hover = Duration(milliseconds: 160);
  static const page = Duration(milliseconds: 240);
  static const data = Duration(milliseconds: 600);
  static const curve = Curves.easeOut;

  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

abstract final class PortalTheme {
  static const radius = BorderRadius.all(Radius.circular(4));
  static const outline = RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: PortalColors.line));

  /// For the few things that float over the page: menus and hover cards.
  static const shadow = [BoxShadow(color: Color(0x14111827), blurRadius: 16, offset: Offset(0, 4))];

  /// The height of a button or a row of choices: larger where fingers use it.
  static double get control => switch (defaultTargetPlatform) {
        TargetPlatform.android || TargetPlatform.iOS => 40,
        _ => 32,
      };

  static TextStyle _type(double size, double line, FontWeight weight, {Color? colour, double spacing = 0}) => TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        height: line / size,
        fontWeight: weight,
        letterSpacing: spacing,
        color: colour ?? PortalColors.ink,
        // Figures in a column line up, and do not jitter while they count.
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static ThemeData get data {
    const scheme = ColorScheme.light(
      primary: PortalColors.accent,
      onPrimary: PortalColors.surface,
      secondary: PortalColors.ink,
      onSecondary: PortalColors.surface,
      secondaryContainer: Color(0xFFE9EFFD),
      onSecondaryContainer: PortalColors.ink,
      surface: PortalColors.surface,
      onSurface: PortalColors.ink,
      onSurfaceVariant: PortalColors.inkMuted,
      outline: PortalColors.mark,
      outlineVariant: PortalColors.line,
      error: Color(0xFFB91C1C),
      surfaceTint: Colors.transparent,
    );
    final text = TextTheme(
      displaySmall: _type(32, 40, FontWeight.w600, spacing: -0.8),
      headlineMedium: _type(20, 24, FontWeight.w600, spacing: -0.3),
      titleLarge: _type(15, 24, FontWeight.w600, spacing: -0.1),
      titleMedium: _type(13, 16, FontWeight.w600),
      titleSmall: _type(13, 16, FontWeight.w500),
      bodyLarge: _type(14, 24, FontWeight.w400),
      bodyMedium: _type(13, 20, FontWeight.w400),
      bodySmall: _type(12, 16, FontWeight.w400, colour: PortalColors.inkMuted),
      labelLarge: _type(13, 16, FontWeight.w500),
      labelMedium: _type(12, 16, FontWeight.w500),
      labelSmall: _type(11, 16, FontWeight.w500, colour: PortalColors.inkMuted, spacing: 0.4),
    );
    final button = Size(0, control);
    const menu = MenuStyle(
      backgroundColor: WidgetStatePropertyAll(PortalColors.surface),
      elevation: WidgetStatePropertyAll(4),
      shadowColor: WidgetStatePropertyAll(Color(0x33111827)),
      shape: WidgetStatePropertyAll(outline),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: Gap.half)),
    );
    OutlineInputBorder field(Color colour, [double width = 1]) =>
        OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: colour, width: width));

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Inter',
      textTheme: text,
      scaffoldBackgroundColor: PortalColors.canvas,
      canvasColor: PortalColors.surface,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: PortalColors.canvas,
      visualDensity: VisualDensity.standard,
      dividerColor: PortalColors.line,
      dividerTheme: const DividerThemeData(color: PortalColors.line, space: 1, thickness: 1),
      iconTheme: const IconThemeData(size: 16, color: PortalColors.inkMuted),
      cardTheme: const CardThemeData(color: PortalColors.surface, elevation: 0, margin: EdgeInsets.zero, shape: outline),
      inputDecorationTheme: InputDecorationThemeData(
        isDense: true,
        filled: true,
        fillColor: PortalColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        labelStyle: text.bodyMedium?.copyWith(color: PortalColors.inkMuted),
        hintStyle: text.bodyMedium?.copyWith(color: PortalColors.inkMuted),
        border: field(PortalColors.line),
        enabledBorder: field(PortalColors.line),
        focusedBorder: field(PortalColors.accent, 1.5),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PortalColors.accent,
          foregroundColor: PortalColors.surface,
          minimumSize: const Size(0, 40),
          textStyle: text.labelLarge,
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: PortalColors.ink,
          iconColor: PortalColors.inkMuted,
          iconSize: 16,
          backgroundColor: PortalColors.surface,
          minimumSize: button,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: text.labelLarge,
          side: const BorderSide(color: PortalColors.line),
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: PortalColors.accent,
          minimumSize: button,
          padding: const EdgeInsets.symmetric(horizontal: Gap.x1),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: text.labelLarge,
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: PortalColors.surface,
        elevation: 4,
        shadowColor: const Color(0x33111827),
        shape: outline,
        textStyle: text.bodyMedium,
      ),
      menuTheme: const MenuThemeData(style: menu),
      menuButtonTheme: MenuButtonThemeData(
        style: MenuItemButton.styleFrom(textStyle: text.bodyMedium, minimumSize: button),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: PortalColors.surface,
        elevation: 8,
        shadowColor: const Color(0x33111827),
        shape: outline,
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: PortalColors.surface,
        rangePickerBackgroundColor: PortalColors.surface,
        shape: outline,
        headerHeadlineStyle: text.headlineMedium,
        rangePickerHeaderHeadlineStyle: text.headlineMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: PortalColors.ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: PortalColors.surface),
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: Gap.x1, vertical: Gap.half),
        textStyle: text.bodySmall?.copyWith(color: PortalColors.surface),
        decoration: const BoxDecoration(color: PortalColors.ink, borderRadius: radius),
      ),
      scrollbarTheme: const ScrollbarThemeData(
        thickness: WidgetStatePropertyAll(6),
        radius: Radius.circular(3),
        thumbColor: WidgetStatePropertyAll(Color(0x409CA3AF)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: PortalColors.accent,
        linearTrackColor: PortalColors.line,
        linearMinHeight: 2,
      ),
    );
  }
}
