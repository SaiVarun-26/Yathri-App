import 'dart:math' as math;

import '../../../core/utils/local_clock.dart';
import '../../trips/domain/transport_mode.dart';
import '../../trips/domain/zone.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/region.dart';

/// Synthetic trips for exploring the portal without a backend. Shown only
/// when the user asks for sample data, always labelled as such, and never
/// written to Firebase.
abstract final class DemoData {
  /// Sample days always look like early evening, so "today" has something in
  /// it whatever time the portal is opened.
  static DateTime now(LocalClock clock) {
    final now = clock.now();
    return now.hour >= 18 ? now : DateTime(now.year, now.month, now.day - 1, 18, 40);
  }

  /// [now] is the moment the sample ends, by default [DemoData.now].
  static List<AnonymousTripSummary> generate(Region region, {int days = 30, int seed = 7, DateTime? now}) {
    final count = 470 * days;
    final rnd = math.Random(seed);
    now ??= DemoData.now(region.config.clock);
    final out = <AnonymousTripSummary>[];

    // The main cities, and one town for every area without one.
    final towns = [
      ...region.cities,
      for (final a in region.smallest)
        if (!region.cities.any((c) => region.of(Zone.fromLatLng(c.lat, c.lng)) == a)) City(a.name, a.lat, a.lng, 5),
    ];

    // Bigger cities produce more trips.
    final weights = [for (final c in towns) c.radiusKm * c.radiusKm];
    final totalWeight = weights.fold(0.0, (a, b) => a + b);
    City pickCity() {
      var r = rnd.nextDouble() * totalWeight;
      for (var i = 0; i < weights.length; i++) {
        r -= weights[i];
        if (r <= 0) return towns[i];
      }
      return towns.first;
    }

    // Each city has a handful of busy places: its known neighbourhoods, then
    // others at random, denser towards the centre.
    final hubs = {
      for (final c in towns)
        c: () {
          final list = [
            for (final l in region.localities)
              if ((l.lat - c.lat).abs() * 111 < c.radiusKm && (l.lng - c.lng).abs() * 109 < c.radiusKm) (l.lat, l.lng),
          ];
          while (list.length < 6 + c.radiusKm ~/ 2) {
            final reach = c.radiusKm * 0.75 * rnd.nextDouble();
            final angle = rnd.nextDouble() * 2 * math.pi;
            final (lat, lng) = (c.lat + reach * math.cos(angle) / 111, c.lng + reach * math.sin(angle) / 109);
            // Not in the sea, for towns on the coast.
            if (region.at(lat, lng) != null || rnd.nextInt(20) == 0) list.add((lat, lng));
          }
          return list;
        }(),
    };
    double nearby() => (rnd.nextDouble() + rnd.nextDouble() - 1) * 0.018;
    Zone placeIn(City c, int hour) {
      final list = hubs[c]!;
      // Squaring favours some places over others, and which ones depends on the
      // time of day: offices, then markets, shops, and homes.
      final u = rnd.nextDouble();
      final from = hour < 12 ? 4 : hour < 17 ? 0 : hour < 21 ? 2 : 7;
      final (lat, lng) = list[((u * u * list.length).floor() + from) % list.length];
      return Zone.fromLatLng(lat + nearby(), lng + nearby());
    }

    TransportMode pickMode(double km) {
      final r = rnd.nextDouble();
      if (km < 2) {
        return r < 0.7
            ? TransportMode.walking
            : r < 0.85
                ? TransportMode.cycling
                : TransportMode.auto;
      }
      if (km < 25) {
        return r < 0.38
            ? TransportMode.bike
            : r < 0.62
                ? TransportMode.bus
                : r < 0.82
                    ? TransportMode.car
                    : r < 0.94
                        ? TransportMode.auto
                        : TransportMode.train;
      }
      return r < 0.45
          ? TransportMode.car
          : r < 0.75
              ? TransportMode.bus
              : TransportMode.train;
    }

    for (var i = 0; i < count; i++) {
      final city = pickCity();
      // People mostly travel to somewhere near, so the closer of a few wins.
      final choices = rnd.nextDouble() < 0.12 ? [for (var k = 0; k < 4; k++) pickCity()] : [city, city];
      final day = DateTime(now.year, now.month, now.day - rnd.nextInt(days));
      final weekend = day.weekday > DateTime.friday;
      final peak = rnd.nextDouble();
      final hour = weekend
          ? 9 + rnd.nextInt(13)
          : peak < 0.34
              ? 7 + rnd.nextInt(4)
              : peak < 0.7
                  ? 17 + rnd.nextInt(4)
                  : 5 + rnd.nextInt(18);
      final start = DateTime(day.year, day.month, day.day, hour);
      if (start.isAfter(now)) continue;

      final origin = placeIn(city, hour);
      var (destination, apart) = (origin, double.infinity);
      for (final c in choices) {
        final place = placeIn(c, hour);
        final dy = (origin.centerLat - place.centerLat) * 111;
        final dx = (origin.centerLng - place.centerLng) * 109;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < apart) (destination, apart) = (place, d);
      }
      final km = math.max(0.8, apart * (1.2 + rnd.nextDouble() * 0.25));

      final mode = pickMode(km);
      final rush = !weekend && ((hour >= 8 && hour <= 10) || (hour >= 17 && hour <= 20));
      final jam = rush ? 1 - math.min(0.55, city.radiusKm / 50) : 1.0;
      final speed = switch (mode) {
            TransportMode.walking => 4.5,
            TransportMode.cycling => 13.0,
            TransportMode.train => 45.0,
            TransportMode.bus => (km > 25 ? 42.0 : 21.0) * jam,
            _ => (km > 25 ? 56.0 : 30.0) * jam,
          } *
          (0.85 + rnd.nextDouble() * 0.3);

      out.add(AnonymousTripSummary(
        originZone: origin,
        destinationZone: destination,
        mode: mode,
        distanceKm: (km * 2).round() / 2,
        hourStart: start,
        durationMinutes: math.max(5, (km / speed * 60 / 5).round() * 5),
      ));
    }
    return out;
  }
}
