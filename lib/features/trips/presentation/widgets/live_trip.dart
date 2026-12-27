import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../providers/tracking_providers.dart';
import 'route_map.dart';

/// The route so far. The only part of the page that follows every position.
class LiveTripMap extends ConsumerWidget {
  const LiveTripMap({super.key, required this.interactive});
  final bool interactive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (route, live) = ref.watch(trackingProvider.select((t) => (t.liveRoute, t.livePosition)));
    if (live == null) {
      return ColoredBox(
        color: AppColors.well,
        child: Center(child: Text('Finding your position…', style: Theme.of(context).textTheme.bodySmall)),
      );
    }
    return RouteMap(route: route, live: live, interactive: interactive);
  }
}

/// Distance, time and speed of the trip being recorded.
class LiveTripFigures extends ConsumerWidget {
  const LiveTripFigures({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final (metres, speed, start) =
        ref.watch(trackingProvider.select((t) => (t.liveDistanceM, t.liveSpeedKmh, t.tripStart)));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const PulsingDot(active: true),
        const SizedBox(width: Gaps.s),
        Expanded(child: Text('Recording your trip', style: text.titleMedium)),
      ]),
      const SizedBox(height: Gaps.l),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Figure(value: Fmt.km(metres / 1000), label: 'Distance')),
        const SizedBox(width: Gaps.l),
        Expanded(child: _Elapsed(since: start)),
        const SizedBox(width: Gaps.l),
        Expanded(child: Figure(value: Fmt.kmh(speed), label: 'Speed')),
      ]),
    ]);
  }
}

/// Counts by itself, so the rest of the page can stay still.
class _Elapsed extends StatefulWidget {
  const _Elapsed({required this.since});
  final DateTime? since;

  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  late final Timer _second;

  @override
  void initState() {
    super.initState();
    _second = Timer.periodic(const Duration(seconds: 1), (_) {
      if (TickerMode.valuesOf(context).enabled) setState(() {});
    });
  }

  @override
  void dispose() {
    _second.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final since = widget.since;
    return Figure(value: Fmt.duration(since == null ? Duration.zero : DateTime.now().difference(since)), label: 'Time');
  }
}

/// A small dot that says whether FlowAtlas is watching. It breathes while
/// something is happening.
class PulsingDot extends StatefulWidget {
  const PulsingDot({super.key, required this.active, this.color = AppColors.accent});
  final bool active;
  final Color color;

  @override
  State<PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<PulsingDot> with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000), value: 1, lowerBound: 0.35);

  void _follow() {
    if (widget.active && !MediaQuery.disableAnimationsOf(context)) {
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
    } else {
      _breath.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(PulsingDot old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _follow();
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _breath,
        child: DecoratedBox(
          decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
          child: const SizedBox.square(dimension: 10),
        ),
      );
}
