import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/area_traffic.dart';
import '../../domain/mobility_analytics.dart';
import '../../domain/region.dart';
import '../../domain/report_tables.dart';
import '../../providers/admin_providers.dart';
import '../portal_theme.dart';
import 'portal_charts.dart';
import 'portal_widgets.dart';

/// The area under the pointer, on the map or in the list beside it.
class HoveredAreaNotifier extends Notifier<Area?> {
  @override
  Area? build() => null;

  void set(Area? area) => state = area;

  /// Ignored if the pointer has already moved on to another area.
  void clear(Area area) {
    if (state == area) state = null;
  }
}

final hoveredAreaProvider =
    NotifierProvider<HoveredAreaNotifier, Area?>(HoveredAreaNotifier.new);

/// Places [child] next to a place on the map without covering it, and always
/// fully inside the view.
class MapHoverCard extends StatelessWidget {
  const MapHoverCard({super.key, required this.beside, required this.child});
  final LatLngBounds beside;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final anchor = Rect.fromPoints(
      camera.latLngToScreenOffset(beside.northWest),
      camera.latLngToScreenOffset(beside.southEast),
    );
    return IgnorePointer(
      child: CustomSingleChildLayout(
        delegate: _BesideAnchor(anchor),
        child: TweenAnimationBuilder<double>(
          key: ValueKey((beside.north, beside.west)),
          tween: Tween(begin: 0, end: 1),
          duration: Motion.of(context, Motion.hover),
          curve: Motion.curve,
          builder: (_, t, child) =>
              Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 4 * (1 - t)), child: child)),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: PortalColors.surface,
              border: Border.all(color: PortalColors.line),
              borderRadius: PortalTheme.radius,
              boxShadow: PortalTheme.shadow,
            ),
            child: Padding(padding: const EdgeInsets.all(Gap.x2), child: child),
          ),
        ),
      ),
    );
  }
}

class _BesideAnchor extends SingleChildLayoutDelegate {
  const _BesideAnchor(this.anchor);
  final Rect anchor;

  static const _gap = Gap.x2;
  static const _margin = Gap.x1;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints(
        maxWidth: math.max(0, math.min(232, constraints.maxWidth - _margin * 2)),
        maxHeight: math.max(0, constraints.maxHeight - _margin * 2),
      );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final right = anchor.right + _gap;
    final x = right + child.width + _margin <= size.width ? right : anchor.left - _gap - child.width;
    return Offset(
      x.clamp(_margin, math.max(_margin, size.width - child.width - _margin)),
      (anchor.center.dy - child.height / 2).clamp(_margin, math.max(_margin, size.height - child.height - _margin)),
    );
  }

  @override
  bool shouldRelayout(_BesideAnchor old) => old.anchor != anchor;
}

/// The area's name and five facts: trips today, congestion, average speed,
/// peak hour and the trend.
class AreaSummary extends ConsumerWidget {
  const AreaSummary({super.key, required this.traffic});

  /// For the filters in force on the page.
  final AreaTraffic traffic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = traffic;
    final today = ref.watch(areaTodayProvider(t.area.level))[t.area] ?? 0;
    final trend = ref.watch(areaTrendProvider(t.area));
    final change = trend.change;
    Widget row(String label, Widget value) => Padding(
          padding: const EdgeInsets.only(top: Gap.x1),
          child: Row(children: [
            Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
            const SizedBox(width: Gap.x1),
            Expanded(child: Align(alignment: Alignment.centerRight, child: value)),
          ]),
        );
    Text value(String s) => Text(s, style: theme.textTheme.labelMedium, textAlign: TextAlign.end);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(t.area.name, style: theme.textTheme.titleMedium),
      row('Trips today', value(today == 0 ? 'Under 5' : formatCount(context, today))),
      row('Congestion', CongestionTag(t.level)),
      row('Average speed', value(t.avgSpeedKmh == null ? 'Too few trips' : regionConfigOf(context).speed(t.avgSpeedKmh!))),
      row('Peak hour', value(peakHourText(t.peakHour))),
      row(
        'Trend',
        change == null && trend.days.every((n) => n == 0)
            ? value('Too few trips')
            : Tooltip(
                message: 'The last 7 days, and today against yesterday',
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Sparkline(trend.days, width: 48)),
                  if (change != null) ...[const SizedBox(width: Gap.x1), value(signedPercent(change))],
                ]),
              ),
      ),
    ]);
  }
}

/// "320 in, 290 out".
String movementText(BuildContext context, AreaTraffic t) {
  String part(int? n) => n == null ? 'under 5' : formatCount(context, n);
  return '${part(t.inbound)} in, ${part(t.outbound)} out';
}

/// "9 am to 10 am".
String peakHourText(int? hour) =>
    hour == null ? 'Too few trips' : '${hourLabel(hour)} to ${hourLabel(hour + 1)}';

class ZoneSummary extends ConsumerWidget {
  const ZoneSummary({super.key, required this.cell});
  final HeatCell cell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(ref.watch(regionProvider).nameOf(cell.zone), style: theme.textTheme.titleMedium),
      const SizedBox(height: Gap.half),
      Text('${formatCount(context, cell.weight)} trips start or end here', style: theme.textTheme.bodySmall),
    ]);
  }
}
