import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/report_tables.dart';
import '../../domain/traffic_filter.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';
import 'region_map.dart';

/// Scrubs or plays through the hours of the day, over a picture of how busy
/// each hour is. The map, the figures beside it and every other page follow
/// the chosen hour.
class TimeSlider extends ConsumerStatefulWidget {
  const TimeSlider({super.key});

  @override
  ConsumerState<TimeSlider> createState() => _TimeSliderState();
}

class _TimeSliderState extends ConsumerState<TimeSlider> {
  static const _firstHour = 5;
  final _focus = FocusNode(debugLabel: 'Hour of the day');
  Timer? _player;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    _player?.cancel();
    super.dispose();
  }

  void _set(int? hour) => ref.read(trafficFilterProvider.notifier).setHour(hour);

  void _stop() => setState(() {
        _player?.cancel();
        _player = null;
      });

  void _play() {
    final hour = ref.read(trafficFilterProvider).hour;
    if (hour == null || hour == 23) _set(_firstHour);
    setState(() {
      _player = Timer.periodic(const Duration(milliseconds: 1100), (_) {
        final now = ref.read(trafficFilterProvider).hour;
        if (now == null || now == 23) return _stop();
        _set(now + 1);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filter = ref.watch(trafficFilterProvider);
    final hourly = ref.watch(dayHoursProvider(ref.watch(selectedAreaProvider))).hourly;
    final hour = filter.hour;
    final playing = _player != null;
    final scaler = MediaQuery.textScalerOf(context);
    final track = 32 + scaler.scale(16);
    final text = hour != null
        ? '${hourLabel(hour)} to ${hourLabel(hour + 1)}'
        : filter.dayPart == DayPart.all
            ? 'All hours'
            : filter.dayPart.hours;

    Widget button(IconData icon, String label, VoidCallback? onTap) => IconButton(
          tooltip: label,
          onPressed: onTap,
          icon: Icon(icon, size: 16),
          color: PortalColors.ink,
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(width: PortalTheme.control, height: PortalTheme.control),
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const RoundedRectangleBorder(borderRadius: PortalTheme.radius),
          ),
        );

    return MapSurface(
      padding: const EdgeInsets.symmetric(horizontal: Gap.x1, vertical: Gap.half),
      child: LayoutBuilder(
        builder: (context, box) => Row(children: [
          button(
            playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            playing ? 'Pause' : 'Play through the day',
            playing ? _stop : _play,
          ),
          const SizedBox(width: Gap.x1),
          Expanded(
            child: SizedBox(
              height: track,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: track,
                  trackShape: _HoursTrack(
                    hourly,
                    [for (var h = 0; h < 24; h++) if (filter.containsHour(h)) h],
                    handle: _focus.hasFocus ? 7 : hour == null ? 0 : 5,
                    style: theme.textTheme.labelSmall!.copyWith(letterSpacing: 0),
                    scaler: scaler,
                  ),
                  thumbShape: SliderComponentShape.noThumb,
                  overlayShape: SliderComponentShape.noOverlay,
                  tickMarkShape: SliderTickMarkShape.noTickMark,
                ),
                child: Slider(
                  focusNode: _focus,
                  max: 23,
                  divisions: 23,
                  value: (hour ?? 12).toDouble(),
                  semanticFormatterCallback: (v) => '${hourLabel(v.round())} to ${hourLabel(v.round() + 1)}',
                  onChanged: (v) {
                    if (playing) _stop();
                    _set(v.round());
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: Gap.x2),
          SizedBox(
            width: math.min(scaler.scale(104), box.maxWidth * 0.3),
            child: Text(text, style: theme.textTheme.labelLarge),
          ),
          button(
            Icons.close_rounded,
            'Show all hours',
            hour == null
                ? null
                : () {
                    if (playing) _stop();
                    _set(null);
                  },
          ),
        ]),
      ),
    );
  }
}

/// Trips in each hour as thin columns, with the chosen hours in colour. The
/// slider's handle runs along their foot.
class _HoursTrack extends SliderTrackShape {
  const _HoursTrack(this.hourly, this.chosen, {required this.handle, required this.style, required this.scaler});
  final List<int> hourly;
  final List<int> chosen;

  /// Its radius. 0 while no single hour is chosen.
  final double handle;

  /// Of the times under the columns.
  final TextStyle style;
  final TextScaler scaler;

  static const _side = Gap.x2;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) =>
      Rect.fromLTWH(offset.dx + _side, offset.dy, math.max(0, parentBox.size.width - _side * 2), parentBox.size.height);

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final rect = getPreferredRect(parentBox: parentBox, offset: offset, sliderTheme: sliderTheme);
    final foot = scaler.scale(16);
    final base = rect.bottom - foot;
    final most = math.max(1, hourly.fold(0, math.max));
    final column = (rect.width / 23 * 0.5).clamp(2.0, 12.0);
    for (var h = 0; h < 24; h++) {
      final x = rect.left + rect.width * h / 23;
      final tall = 2 + (rect.height - foot - 6) * hourly[h] / most;
      context.canvas.drawRect(
        Rect.fromLTRB(x - column / 2, base - tall, x + column / 2, base),
        Paint()..color = chosen.contains(h) ? PortalColors.accent.withValues(alpha: 0.55) : PortalColors.line,
      );
    }
    context.canvas.drawRect(
      Rect.fromLTRB(rect.left - _side, base, rect.right + _side, base + 1),
      Paint()..color = PortalColors.line,
    );
    // As many times as fit. A phone has room for every other one.
    var free = double.negativeInfinity;
    for (final h in const [0, 6, 12, 18, 23]) {
      final time = TextPainter(
        text: TextSpan(text: hourLabel(h), style: style),
        textScaler: scaler,
        textDirection: textDirection,
      )..layout();
      final left = rect.left + rect.width * h / 23 - time.width / 2;
      if (left < free) continue;
      time.paint(context.canvas, Offset(left, base + 1));
      free = left + time.width + Gap.x1;
    }
    if (handle == 0) return;
    context.canvas
      ..drawCircle(Offset(thumbCenter.dx, base), handle + 1.5, Paint()..color = PortalColors.surface)
      ..drawCircle(Offset(thumbCenter.dx, base), handle, Paint()..color = PortalColors.accent);
  }

  @override
  bool operator ==(Object other) =>
      other is _HoursTrack &&
      other.handle == handle &&
      other.style == style &&
      other.scaler == scaler &&
      listEquals(other.hourly, hourly) &&
      listEquals(other.chosen, chosen);

  @override
  int get hashCode => Object.hash(Object.hashAll(hourly), Object.hashAll(chosen), handle, style, scaler);
}
