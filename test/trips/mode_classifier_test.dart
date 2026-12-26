import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/trips/domain/track_point.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';
import 'package:yathri/features/trips/domain/trip.dart';
import 'package:yathri/features/trips/services/mode_classifier.dart';

/// A simulated journey with one fix every two seconds. These check that the
/// classifier tells clearly different movement apart. They cannot show how
/// often it is right on real roads; only recorded trips can.
List<TrackPoint> _ride({
  required int seed,
  required double cruiseKmh,
  required double accel,
  required double brake,
  required double wobble,
  required double curve,
  double? stopEveryM,
  int stopSeconds = 0,
  int minutes = 15,
}) {
  final random = math.Random(seed);
  double noise(double spread) => (random.nextDouble() + random.nextDouble() - 1) * spread;
  const step = 2.0;
  final out = <TrackPoint>[];
  var (lat, lng) = (13.0, 80.2);
  var (speed, heading, sinceStop, standing) = (0.0, 0.7, 0.0, 0.0);
  var target = cruiseKmh / 3.6;
  final start = DateTime(2026, 12, 21, 9);
  for (var t = 0.0; t < minutes * 60; t += step) {
    if (standing > 0) {
      standing -= step;
      speed = 0;
    } else {
      final stopping = stopEveryM != null && sinceStop > stopEveryM - speed * speed / (2 * brake);
      final wanted = stopping ? 0.0 : target;
      speed += (wanted - speed).clamp(-brake * step, accel * step);
      if (stopping && speed < 0.6) {
        speed = 0;
        standing = stopSeconds * (0.7 + random.nextDouble() * 0.6);
        sinceStop = 0;
        target = cruiseKmh / 3.6 * (0.85 + random.nextDouble() * 0.3);
      }
    }
    final metres = speed * step;
    sinceStop += metres;
    heading += noise(curve) * metres / 100;
    lat += metres * math.cos(heading) / 111195;
    lng += metres * math.sin(heading) / 111195 / math.cos(lat * math.pi / 180);
    out.add(TrackPoint(
      lat: lat + noise(2) / 111195,
      lng: lng + noise(2) / 111195,
      time: start.add(Duration(milliseconds: (t * 1000).round())),
      speed: speed == 0 ? 0 : math.max(0, speed + noise(wobble)),
      accuracy: 6,
    ));
  }
  return out;
}

void main() {
  const classifier = ModeClassifier();
  final journeys = <TransportMode, List<TrackPoint> Function(int)>{
    TransportMode.walking: (s) =>
        _ride(seed: s, cruiseKmh: 4.6, accel: 0.5, brake: 0.5, wobble: 0.35, curve: 2.4, stopEveryM: 450, stopSeconds: 12),
    TransportMode.cycling: (s) =>
        _ride(seed: s, cruiseKmh: 15, accel: 0.5, brake: 0.8, wobble: 0.8, curve: 1.1, stopEveryM: 1100, stopSeconds: 15),
    TransportMode.bike: (s) =>
        _ride(seed: s, cruiseKmh: 34, accel: 1.8, brake: 2.3, wobble: 1.6, curve: 0.8, stopEveryM: 600, stopSeconds: 16),
    TransportMode.car: (s) => _ride(
        seed: s, cruiseKmh: 62, accel: 1.4, brake: 1.7, wobble: 0.8, curve: 0.35, stopEveryM: 1500, stopSeconds: 25, minutes: 25),
    TransportMode.bus: (s) => _ride(
        seed: s, cruiseKmh: 30, accel: 0.8, brake: 1.0, wobble: 0.5, curve: 0.45, stopEveryM: 430, stopSeconds: 22, minutes: 25),
    TransportMode.train: (s) => _ride(
        seed: s, cruiseKmh: 80, accel: 0.4, brake: 0.6, wobble: 0.2, curve: 0.05, stopEveryM: 6000, stopSeconds: 40, minutes: 30),
  };

  for (final MapEntry(key: mode, value: journey) in journeys.entries) {
    test('recognises ${mode.label.toLowerCase()} from how it moves', () {
      final results = [for (var s = 1; s <= 20; s++) classifier.classify(journey(s))];
      final wrong = [for (final r in results) if (r.mode != mode) (r.mode.name, r.confidence)];
      // A scooter and a car overlap in city traffic, so a few misses are
      // expected. What must never happen is a miss shown as certain.
      expect(wrong.length, lessThanOrEqualTo(4), reason: '$wrong');
      expect(wrong.where((w) => w.$2 >= Trip.confidentModeThreshold), isEmpty, reason: '$wrong');
    });
  }

  test('admits it does not know from a couple of points', () {
    expect(classifier.classify(journeys[TransportMode.car]!(1).take(3).toList()).mode, TransportMode.unknown);
  });

  test('is less sure when there is little to go on', () {
    final trip = journeys[TransportMode.bus]!(1);
    final short = classifier.classify(trip.take(12).toList());
    expect(short.confidence, lessThan(classifier.classify(trip).confidence));
  });
}
