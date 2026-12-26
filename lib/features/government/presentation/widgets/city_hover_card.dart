import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/city_traffic.dart';
import '../../domain/mobility_analytics.dart';
import '../../domain/tamil_nadu.dart';
import '../portal_theme.dart';
import 'portal_widgets.dart';

/// The city under the pointer, on the map or in the list beside it.
class HoveredCityNotifier extends Notifier<City?> {
  @override
  City? build() => null;

  void set(City city) => state = city;

  /// Ignored if the pointer has already moved on to another city.
  void clear(City city) {
    if (state == city) state = null;
  }
}

final hoveredCityProvider = NotifierProvider<HoveredCityNotifier, City?>(HoveredCityNotifier.new);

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

String formatCount(int n) => NumberFormat.decimalPattern('en_IN').format(n);

String delayText(double? delay) =>
    delay == null ? 'Too few trips' : '+${(delay * 100).round()}% travel time';

/// City name, trips, congestion, average speed and population movement.
class CitySummary extends StatelessWidget {
  const CitySummary({super.key, required this.traffic});
  final CityTraffic traffic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = traffic;
    if (!t.hasData) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(t.city.name, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text('Fewer than 5 trips. Hidden to protect privacy.', style: theme.textTheme.bodySmall),
      ]);
    }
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
      Text(t.city.name, style: theme.textTheme.titleMedium),
      const SizedBox(height: 2),
      row('Trips', value(formatCount(t.trips))),
      row('Congestion', CongestionTag(t.level)),
      row('Average speed', value(t.avgSpeedKmh == null ? 'Too few trips' : '${t.avgSpeedKmh!.round()} km/h')),
      row('Population movement', value(movementText(t))),
    ]);
  }
}

/// "320 in, 290 out".
String movementText(CityTraffic t) {
  String part(int? n) => n == null ? 'under 5' : formatCount(n);
  return '${part(t.inbound)} in, ${part(t.outbound)} out';
}

class ZoneSummary extends StatelessWidget {
  const ZoneSummary({super.key, required this.cell});
  final HeatCell cell;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(TamilNadu.nameOf(cell.zone), style: theme.textTheme.titleMedium),
      const SizedBox(height: 2),
      Text('${formatCount(cell.weight)} trips start or end here', style: theme.textTheme.bodySmall),
    ]);
  }
}
