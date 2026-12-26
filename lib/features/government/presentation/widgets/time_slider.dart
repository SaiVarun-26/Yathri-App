import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/report_tables.dart';
import '../../domain/traffic_filter.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';

/// Scrubs or plays through the hours of the day. The map, the figures beside
/// it and every other page follow the chosen hour.
class TimeSlider extends ConsumerStatefulWidget {
  const TimeSlider({super.key});

  @override
  ConsumerState<TimeSlider> createState() => _TimeSliderState();
}

class _TimeSliderState extends ConsumerState<TimeSlider> {
  static const _firstHour = 5;
  Timer? _player;

  @override
  void dispose() {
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
    final hour = filter.hour;
    final playing = _player != null;
    final text = hour != null
        ? '${hourLabel(hour)} to ${hourLabel(hour + 1)}'
        : filter.dayPart == DayPart.all
            ? 'All hours'
            : filter.dayPart.hours;

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: PortalColors.surface,
        border: Border(top: BorderSide(color: PortalColors.line)),
      ),
      child: LayoutBuilder(
        builder: (context, box) => Row(children: [
          IconButton(
            tooltip: playing ? 'Pause' : 'Play through the day',
            onPressed: playing ? _stop : _play,
            icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: PortalColors.accent),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                activeTrackColor: PortalColors.line,
                inactiveTrackColor: PortalColors.line,
                thumbColor: hour == null ? PortalColors.bar : PortalColors.accent,
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                tickMarkShape: SliderTickMarkShape.noTickMark,
              ),
              child: Slider(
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
          SizedBox(
            width: math.min(MediaQuery.textScalerOf(context).scale(112), box.maxWidth * 0.35),
            child: Text(text, style: theme.textTheme.labelLarge),
          ),
          IconButton(
            tooltip: 'Show all hours',
            onPressed: hour == null
                ? null
                : () {
                    if (playing) _stop();
                    _set(null);
                  },
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ]),
      ),
    );
  }
}
