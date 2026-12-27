import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/area_traffic.dart';
import '../../domain/mobility_analytics.dart';
import '../../domain/region.dart';
import '../../domain/report_tables.dart';
import '../../providers/admin_providers.dart';
import '../../services/report_export.dart';
import '../portal_theme.dart';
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

/// Places [child] beside a point on the map, always fully inside the view.
class MapHoverCard extends StatelessWidget {
  const MapHoverCard({super.key, required this.position, required this.child});
  final LatLng position;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final anchor = MapCamera.of(context).latLngToScreenOffset(position);
    return IgnorePointer(
      child: CustomSingleChildLayout(
        delegate: _BesideAnchor(anchor),
        child: TweenAnimationBuilder<double>(
          key: ValueKey(position),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 140),
          builder: (_, v, child) => Opacity(opacity: v, child: child),
          child: Material(
            color: PortalColors.surface,
            elevation: 3,
            shadowColor: Colors.black38,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
              side: const BorderSide(color: PortalColors.line),
            ),
            child: Padding(padding: const EdgeInsets.all(12), child: child),
          ),
        ),
      ),
    );
  }
}

class _BesideAnchor extends SingleChildLayoutDelegate {
  const _BesideAnchor(this.anchor);
  final Offset anchor;
  static const _gap = 18.0;
  static const _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints(
        maxWidth: math.min(260, math.max(0, constraints.maxWidth - _margin * 2)),
        maxHeight: math.max(0, constraints.maxHeight - _margin * 2),
      );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final right = anchor.dx + _gap;
    final x = right + child.width + _margin <= size.width ? right : anchor.dx - _gap - child.width;
    return Offset(
      x.clamp(_margin, math.max(_margin, size.width - child.width - _margin)),
      (anchor.dy - child.height / 2).clamp(_margin, math.max(_margin, size.height - child.height - _margin)),
    );
  }

  @override
  bool shouldRelayout(_BesideAnchor old) => old.anchor != anchor;
}

/// Area name, today's trips, congestion, average speed, travel time and peak
/// hour.
class AreaSummary extends StatelessWidget {
  const AreaSummary({super.key, required this.traffic, required this.today});
  final AreaTraffic traffic;

  /// Trips today, whatever the filter. 0 when under the privacy minimum.
  final int today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = traffic;
    Widget row(String label, Widget value) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
            const SizedBox(width: 12),
            Flexible(child: value),
          ]),
        );
    Text value(String s) => Text(s, style: theme.textTheme.labelLarge, textAlign: TextAlign.end);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(t.area.name, style: theme.textTheme.titleMedium),
      const SizedBox(height: 2),
      row('Trips today', value(today == 0 ? 'Under 5' : formatCount(context, today))),
      if (!t.hasData)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Fewer than 5 trips match the filters, so the rest is hidden.', style: theme.textTheme.bodySmall),
        )
      else ...[
        row('Trips for these filters', value(formatCount(context, t.trips))),
        row('Congestion', CongestionTag(t.level)),
        row('Average speed', value(t.avgSpeedKmh == null ? 'Too few trips' : regionConfigOf(context).speed(t.avgSpeedKmh!))),
        row('Average travel time', value(minutesText(t.avgMinutes))),
        row('Peak hour', value(peakHourText(t.peakHour))),
        row('Population movement', value(movementText(context, t))),
      ],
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
      const SizedBox(height: 2),
      Text('${formatCount(context, cell.weight)} trips start or end here', style: theme.textTheme.bodySmall),
    ]);
  }
}
