import 'package:flutter/foundation.dart';

import '../../trips/domain/transport_mode.dart';
import 'anonymous_trip_summary.dart';
import 'area_traffic.dart';

/// The headline figures for any group of trips: a day, an area, a month.
/// All are empty when the group is smaller than the privacy minimum.
@immutable
class TravelTotals {
  const TravelTotals._({
    required this.trips,
    required this.km,
    required this.avgMinutes,
    required this.speedKmh,
    required this.delay,
    required this.publicShare,
    required this.mainMode,
    required this.co2Kg,
  });

  static const none = TravelTotals._(
      trips: 0, km: 0, avgMinutes: null, speedKmh: null, delay: null, publicShare: null, mainMode: null, co2Kg: 0);

  factory TravelTotals.of(
    Iterable<AnonymousTripSummary> group,
    CongestionModel model, {
    int minGroupSize = 5,
  }) {
    final trips = group is List<AnonymousTripSummary> ? group : group.toList();
    if (trips.length < minGroupSize) return none;
    var km = 0.0;
    var minutes = 0;
    var timed = 0;
    var public = 0;
    var grams = 0.0;
    final modes = <TransportMode, int>{};
    for (final t in trips) {
      modes[t.mode] = (modes[t.mode] ?? 0) + 1;
      km += t.distanceKm;
      grams += t.mode.gramsCo2PerKm * t.distanceKm;
      if (t.mode.isPublic) public++;
      if (t.durationMinutes > 0) {
        minutes += t.durationMinutes;
        timed++;
      }
    }
    final main = modes.entries.reduce((a, b) => b.value > a.value ? b : a);
    return TravelTotals._(
      trips: trips.length,
      km: km,
      avgMinutes: timed < minGroupSize ? null : minutes / timed,
      speedKmh: CongestionModel.averageKmh(trips, minGroupSize: minGroupSize),
      delay: model.delay(trips, minGroupSize: minGroupSize),
      publicShare: public / trips.length,
      mainMode: main.value < minGroupSize ? null : (main.key, main.value / trips.length),
      co2Kg: grams / 1000,
    );
  }

  final int trips;
  final double km;
  final double? avgMinutes;

  /// Average door-to-door speed on the road.
  final double? speedKmh;

  /// Extra travel time as a fraction: 0.4 means journeys take 40% longer
  /// than they would on a clear road.
  final double? delay;
  final double? publicShare;

  /// The most used mode and its share of trips.
  final (TransportMode, double)? mainMode;

  /// Rough estimate from average emissions per kilometre for each mode.
  final double co2Kg;

  bool get hasData => trips > 0;
  double? get avgKm => hasData ? km / trips : null;
}
