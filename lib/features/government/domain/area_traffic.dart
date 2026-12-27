import 'package:flutter/foundation.dart';

import '../../trips/domain/transport_mode.dart';
import '../../trips/domain/zone.dart';
import 'anonymous_trip_summary.dart';
import 'region.dart';
import 'mobility_analytics.dart';
import 'traffic_filter.dart';
import 'travel_totals.dart';

/// How much longer road journeys take than they do on a clear road.
enum CongestionLevel {
  free('Free flow'),
  moderate('Moderate'),
  heavy('Heavy'),
  severe('Severe');

  const CongestionLevel(this.label);
  final String label;

  /// [delay] is the extra travel time as a fraction: 0.4 means 40% longer.
  static CongestionLevel of(double delay) {
    if (delay < 0.15) return CongestionLevel.free;
    if (delay < 0.40) return CongestionLevel.moderate;
    if (delay < 0.80) return CongestionLevel.heavy;
    return CongestionLevel.severe;
  }
}

/// Learns what "clear road" speed looks like from the anonymous summaries
/// themselves, then measures how far other journeys fall below it.
///
/// A bus is slower than a car and a short hop is slower than a highway run, so
/// each journey is only ever compared with others of the same mode and
/// similar length. Clear-road speed is the 85th percentile of that group, the
/// usual engineering definition of free-flow speed.
class CongestionModel {
  CongestionModel._(this._freeFlow);

  static const _percentile = 0.85;
  static const _minSamples = 20;

  final Map<(TransportMode, int), double> _freeFlow;

  /// Build from the widest set of trips available, not the filtered one, or
  /// a filter for the evening peak would make the peak look normal.
  factory CongestionModel.learn(Iterable<AnonymousTripSummary> trips) {
    final speeds = <(TransportMode, int), List<double>>{};
    for (final t in trips) {
      if (!_measurable(t)) continue;
      speeds.putIfAbsent((t.mode, _band(t.distanceKm)), () => []).add(_kmh(t));
    }
    return CongestionModel._({
      for (final e in speeds.entries)
        if (e.value.length >= _minSamples)
          e.key: (e.value..sort())[((e.value.length - 1) * _percentile).round()],
    });
  }

  static double _kmh(AnonymousTripSummary t) => t.distanceKm / (t.durationMinutes / 60);

  /// Distances are rounded to 0.5 km and durations to 5 minutes, so very
  /// short trips say nothing reliable about speed.
  static bool _measurable(AnonymousTripSummary t) =>
      t.mode.isRoadTraffic && t.distanceKm >= 1 && t.durationMinutes >= 5;

  static int _band(double km) => km < 5
      ? 0
      : km < 15
          ? 1
          : 2;

  /// Extra travel time across [trips], or null when too few can be measured.
  double? delay(Iterable<AnonymousTripSummary> trips, {int minGroupSize = 5}) {
    var actual = 0.0;
    var clear = 0.0;
    var n = 0;
    for (final t in trips) {
      if (!_measurable(t)) continue;
      final free = _freeFlow[(t.mode, _band(t.distanceKm))];
      if (free == null) continue;
      actual += t.durationMinutes;
      clear += t.distanceKm / free * 60;
      n++;
    }
    if (n < minGroupSize || clear <= 0) return null;
    final extra = actual / clear - 1;
    return extra < 0 ? 0 : extra;
  }

  /// Average door-to-door road speed, or null when too few can be measured.
  static double? averageKmh(Iterable<AnonymousTripSummary> trips, {int minGroupSize = 5}) {
    var km = 0.0;
    var minutes = 0;
    var n = 0;
    for (final t in trips) {
      if (!_measurable(t)) continue;
      km += t.distanceKm;
      minutes += t.durationMinutes;
      n++;
    }
    return n < minGroupSize ? null : km / (minutes / 60);
  }
}

/// Traffic in and around one area. Every figure is null or hidden when it
/// would rest on fewer than the minimum group of trips.
@immutable
class AreaTraffic {
  const AreaTraffic({
    required this.area,
    required this.totals,
    required this.peakHour,
    required this.inbound,
    required this.outbound,
  });

  final Area area;

  /// Trips that start or end here.
  final TravelTotals totals;

  /// The hour in which most of them started.
  final int? peakHour;

  /// Trips arriving from, and leaving for, somewhere outside the area.
  /// Null when suppressed.
  final int? inbound;
  final int? outbound;

  int get trips => totals.trips;
  double? get avgSpeedKmh => totals.speedKmh;
  double? get avgMinutes => totals.avgMinutes;
  double? get delay => totals.delay;
  bool get hasData => totals.hasData;
  CongestionLevel? get level => delay == null ? null : CongestionLevel.of(delay!);

  /// Positive when more people arrive than leave.
  int? get netMovement => inbound == null || outbound == null ? null : inbound! - outbound!;
}

abstract final class AreaTrafficBuilder {
  static bool touches(Region region, AnonymousTripSummary t, Area area) =>
      (region.of(t.originZone)?.isWithin(area) ?? false) || (region.of(t.destinationZone)?.isWithin(area) ?? false);

  /// One entry for each of [areas], busiest first. They must all be on the
  /// same level, and are the smallest ones if not given. Areas without enough
  /// trips are kept, so the list never silently drops a place.
  static List<AreaTraffic> build(
    List<AnonymousTripSummary> trips,
    CongestionModel model,
    Region region, {
    List<Area>? areas,
    int minGroupSize = 5,
  }) {
    final byArea = {for (final a in areas ?? region.smallest) a: <AnonymousTripSummary>[]};
    if (byArea.isEmpty) return const [];
    final level = byArea.keys.first.level;
    Area? areaOf(Zone zone) => region.of(zone)?.atLevel(level);

    for (final t in trips) {
      final from = areaOf(t.originZone);
      final to = areaOf(t.destinationZone);
      byArea[from]?.add(t);
      if (to != from) byArea[to]?.add(t);
    }

    final out = <AreaTraffic>[];
    for (final MapEntry(key: area, value: list) in byArea.entries) {
      final totals = TravelTotals.of(list, model, minGroupSize: minGroupSize);
      final hourly = List<int>.filled(24, 0);
      var inbound = 0;
      var outbound = 0;
      for (final t in list) {
        hourly[t.hour]++;
        if (areaOf(t.originZone) != area) inbound++;
        if (areaOf(t.destinationZone) != area) outbound++;
      }
      var peak = 0;
      for (var h = 1; h < 24; h++) {
        if (hourly[h] > hourly[peak]) peak = h;
      }
      int? visible(int n) => !totals.hasData || (n > 0 && n < minGroupSize) ? null : n;
      out.add(AreaTraffic(
        area: area,
        totals: totals,
        peakHour: hourly[peak] < minGroupSize ? null : peak,
        inbound: visible(inbound),
        outbound: visible(outbound),
      ));
    }
    return out..sort((a, b) => a.trips == b.trips ? a.area.name.compareTo(b.area.name) : b.trips.compareTo(a.trips));
  }

  /// Trip starts and ends per 1 km zone inside [area], or in the whole region
  /// when that is null, busiest first. Zones below the minimum group are left
  /// out.
  ///
  /// With a [block] of more than 1, that many zones by that many are counted
  /// as one, under the zone in their middle. Seen from far away this shows
  /// towns whose single zones are all too quiet, by the same minimum.
  static List<HeatCell> heat(
    List<AnonymousTripSummary> trips,
    Region region,
    Area? area, {
    int block = 1,
    int minGroupSize = 5,
  }) {
    final counts = <Zone, int>{};
    Zone? placeOf(Zone zone) {
      final smallest = region.of(zone);
      return smallest == null || area != null && !smallest.isWithin(area) ? null : _blockOf(zone, block);
    }

    for (final t in trips) {
      for (final z in {?placeOf(t.originZone), ?placeOf(t.destinationZone)}) {
        counts[z] = (counts[z] ?? 0) + 1;
      }
    }
    return [
      for (final e in counts.entries)
        if (e.value >= minGroupSize) HeatCell(e.key, e.value),
    ]..sort((a, b) => b.weight.compareTo(a.weight));
  }

  static Zone _blockOf(Zone zone, int size) {
    int middle(int index) => (index / size).floor() * size + size ~/ 2;
    return size == 1 ? zone : Zone(middle(zone.latIndex), middle(zone.lngIndex));
  }

  /// The most trips any one place reaches at any time of day. Shading is
  /// measured against this, so a quiet hour looks quiet instead of being
  /// stretched to fill the scale.
  ///
  /// [trips] should not be filtered by time of day. Places are the areas
  /// directly inside [inside], or its 1 km zones when it has none. If [block]
  /// is given they are the blocks of [heat] instead.
  static int busiest(
    List<AnonymousTripSummary> trips,
    TrafficFilter filter,
    Region region, {
    Area? inside,
    int? block,
  }) {
    final areas = region.childrenOf(inside).toSet();
    Object? placeOf(Zone zone) {
      final smallest = region.of(zone);
      if (block != null || areas.isEmpty) {
        final counts = smallest != null && (inside == null || smallest.isWithin(inside));
        return counts ? _blockOf(zone, block ?? 1) : null;
      }
      final area = smallest?.atLevel(areas.first.level);
      return areas.contains(area) ? area : null;
    }

    final counts = <(Object, int), int>{};
    var most = 0;
    for (final t in trips) {
      final time = filter.hour != null
          ? t.hour
          : filter.dayPart == DayPart.all
              ? 0
              : DayPart.values.lastIndexWhere((p) => p.contains(t.hour));
      for (final place in {?placeOf(t.originZone), ?placeOf(t.destinationZone)}) {
        final n = counts.update((place, time), (n) => n + 1, ifAbsent: () => 1);
        if (n > most) most = n;
      }
    }
    return most;
  }
}
