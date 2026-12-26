import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/trips/domain/track_point.dart';
import 'package:yathri/features/trips/domain/trip.dart';
import 'package:yathri/features/trips/domain/trip_segments.dart';
import 'package:yathri/features/trips/services/trip_detection_engine.dart';

/// Drives the engine with one fix every five seconds.
class _Phone {
  _Phone() {
    engine = TripDetectionEngine(onTripCompleted: trips.add, onPhaseChanged: phases.add);
    fix();
  }

  late final TripDetectionEngine engine;
  final trips = <Trip>[];
  final phases = <TrackingPhase>[];
  DateTime now = DateTime(2026, 12, 21, 9);
  double lat = 13.0080;

  void fix({double speed = 0, double accuracy = 8}) =>
      engine.ingest(TrackPoint(lat: lat, lng: 80.2130, time: now, speed: speed, accuracy: accuracy));

  /// Heads north at 36 km/h.
  void ride(int fixes) {
    for (var i = 0; i < fixes; i++) {
      now = now.add(const Duration(seconds: 5));
      lat += 50 / 111195;
      fix(speed: 10);
    }
  }

  void stand(int fixes) {
    for (var i = 0; i < fixes; i++) {
      now = now.add(const Duration(seconds: 5));
      fix();
    }
  }

  /// No fixes arrive; only the service's timer runs.
  void silence(Duration d) {
    now = now.add(d);
    engine.tick(now);
  }
}

void main() {
  test('carries on with a trip after the service was stopped half way', () {
    final whole = _Phone()..ride(80);
    whole.silence(const Duration(minutes: 3));

    final before = _Phone()..ride(40);
    final after = _Phone()
      ..now = before.now
      ..lat = before.lat;
    after.engine.restore(before.engine.currentRoute, before.now.add(const Duration(seconds: 40)));
    expect(after.engine.phase, TrackingPhase.travelling);
    after
      ..ride(40)
      ..silence(const Duration(minutes: 3));

    final (a, b) = (after.trips.single, whole.trips.single);
    expect(a.startTime, b.startTime);
    expect(a.endTime, b.endTime);
    expect(a.distanceMeters, closeTo(b.distanceMeters, 1));
    expect(a.mode, b.mode);
  });

  test('saves the trip at once if it had ended by the time the service is back', () {
    final before = _Phone()..ride(60);
    final after = _Phone();
    after.engine.restore(before.engine.currentRoute, before.now.add(const Duration(hours: 2)));
    expect(after.trips.single.endTime, before.now);
    expect(after.engine.phase, TrackingPhase.waiting);
  });

  test('forgets the trip being recorded when the user erases their data', () {
    final p = _Phone()..ride(60);
    p.engine.discard();
    p.silence(const Duration(minutes: 5));
    expect(p.trips, isEmpty);
  });

  test('the timeline adds up to the trip', () {
    final p = _Phone()
      ..ride(30)
      ..stand(24)
      ..ride(30);
    p.silence(const Duration(minutes: 3));
    final t = p.trips.single;
    final timeline = TripSegments.of(t);
    expect([for (final s in timeline) s.isStop], [false, true, false]);
    expect(timeline.fold(0.0, (a, s) => a + s.distanceMeters), closeTo(t.distanceMeters, 1e-6));
  });

  test('records a ride from its first to its last movement', () {
    final p = _Phone()..ride(60);
    final arrived = p.now;
    p.silence(const Duration(minutes: 3));

    final t = p.trips.single;
    expect(t.distanceMeters, closeTo(3000, 5));
    expect(t.startTime, DateTime(2026, 12, 21, 9));
    expect(t.endTime, arrived);
    expect(t.avgSpeedKmh, closeTo(36, 0.5));
    expect(p.phases, [TrackingPhase.detecting, TrackingPhase.travelling, TrackingPhase.waiting]);
  });

  test('a two minute stop does not split the trip', () {
    final p = _Phone()
      ..ride(30)
      ..stand(24)
      ..ride(30)
      ..silence(const Duration(minutes: 3));
    expect(p.trips.single.distanceMeters, closeTo(3000, 5));
    expect(p.trips.single.movingSeconds, 300);
  });

  test('a long stop makes two trips', () {
    final p = _Phone()
      ..ride(30)
      ..silence(const Duration(minutes: 10))
      ..ride(30)
      ..silence(const Duration(minutes: 3));
    expect(p.trips, hasLength(2));
  });

  test('ignores a short walk and a brief movement', () {
    final p = _Phone()
      ..ride(4) // 200 m
      ..silence(const Duration(minutes: 3))
      ..ride(2)
      ..silence(const Duration(seconds: 61));
    expect(p.trips, isEmpty);
    expect(p.engine.phase, TrackingPhase.waiting);
  });

  test('ignores jumps and inaccurate fixes', () {
    final p = _Phone()..ride(30);
    final lat = p.lat;
    p
      ..lat = lat + 1
      ..now = p.now.add(const Duration(seconds: 1))
      ..fix(speed: 10) // 111 km in a second
      ..lat = lat + 0.01
      ..fix(speed: 10, accuracy: 200)
      ..lat = lat
      ..ride(30)
      ..silence(const Duration(minutes: 3));
    expect(p.trips.single.distanceMeters, closeTo(3000, 5));
  });

  test('a fix from hours ago does not backdate the trip', () {
    final p = _Phone()..now = DateTime(2026, 12, 21, 11);
    p
      ..ride(60)
      ..silence(const Duration(minutes: 3));
    expect(p.trips.single.startTime, DateTime(2026, 12, 21, 11, 0, 5));
  });
}
