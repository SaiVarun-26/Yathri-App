import 'dart:math' as math;

import '../../../core/utils/india_time.dart';
import '../../trips/domain/transport_mode.dart';
import '../../trips/domain/zone.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/tamil_nadu.dart';

/// Synthetic trips for exploring the portal without a backend. Shown only
/// when the user asks for sample data, always labelled as such, and never
/// written to Firebase.
abstract final class DemoData {
  static List<AnonymousTripSummary> generate({int count = 9000, int seed = 7}) {
    final rnd = math.Random(seed);
    final now = IndiaTime.now();
    final out = <AnonymousTripSummary>[];

    // Bigger cities produce more trips.
    final weights = [for (final c in TamilNadu.cities) c.radiusKm * c.radiusKm];
    final totalWeight = weights.fold(0.0, (a, b) => a + b);
    City pickCity() {
      var r = rnd.nextDouble() * totalWeight;
      for (var i = 0; i < weights.length; i++) {
        r -= weights[i];
        if (r <= 0) return TamilNadu.cities[i];
      }
      return TamilNadu.cities.first;
    }

    // Each city has a handful of busy places, denser towards the centre.
    final hubs = {
      for (final c in TamilNadu.cities)
        c: [
          for (var i = 0; i < 6 + c.radiusKm ~/ 2; i++)
            () {
              final reach = c.radiusKm * 0.75 * rnd.nextDouble();
              final angle = rnd.nextDouble() * 2 * math.pi;
              // The Bay of Bengal is east of Chennai; keep its hubs on land.
              final east = math.sin(angle) * (c.id == 'chennai' ? 0.25 : 1);
              return Zone.fromLatLng(
                c.lat + reach * math.cos(angle) / 111,
                c.lng + (east - (c.id == 'chennai' ? 0.2 : 0)) * reach / 109,
              );
            }(),
        ],
    };
    Zone hubIn(City c) {
      final list = hubs[c]!;
      // Squaring favours the first hubs, so some places are clearly busier.
      final u = rnd.nextDouble();
      return list[(u * u * list.length).floor()];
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
      final intercity = rnd.nextDouble() < 0.09;
      final other = intercity ? pickCity() : city;
      final origin = hubIn(city);
      final destination = hubIn(other);

      final dy = (origin.centerLat - destination.centerLat) * 111;
      final dx = (origin.centerLng - destination.centerLng) * 109;
      final km = math.max(0.8, math.sqrt(dx * dx + dy * dy) * (1.2 + rnd.nextDouble() * 0.25));

      final day = DateTime(now.year, now.month, now.day - rnd.nextInt(30));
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
