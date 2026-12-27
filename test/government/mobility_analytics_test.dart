import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/domain/mobility_analytics.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';

import '../fixtures.dart';

void main() {
  late MobilityAnalytics analytics;
  setUpAll(() async => analytics = MobilityAnalytics(await loadRegion(tamilNadu)));

  test('hides hours and modes with fewer than five trips', () {
    final s = analytics.summarise([
      for (var i = 0; i < 10; i++) summary(),
      for (var i = 0; i < 3; i++) summary(mode: TransportMode.walking, at: DateTime(2026, 12, 21, 3)),
    ]);
    expect(s.totalTrips, 13);
    expect(s.hourly[9], 10);
    expect(s.hourly[3], 0);
    expect(s.modeShare.keys, [TransportMode.car]);
    expect(s.peakHours, [9]);
    expect(s.suppressedCells, 2);
  });

  test('hides quiet days', () {
    final s = analytics.summarise([
      for (var i = 0; i < 5; i++) summary(),
      for (var i = 0; i < 4; i++) summary(at: DateTime(2026, 12, 22, 9)),
    ]);
    expect(s.dailyTrips.map((e) => e.key), [DateTime(2026, 12, 21)]);
  });

  test('hides rare origin and destination pairs and areas', () {
    final s = analytics.summarise([
      for (var i = 0; i < 6; i++) summary(),
      for (var i = 0; i < 4; i++) summary(from: guindy, to: egmore),
    ]);
    expect(s.topOd.map((p) => p.destination), [velachery]);
    expect(s.heat.map((c) => c.zone), [guindy, velachery]);
  });

  test('suggests buses on a busy corridor that is mostly private vehicles', () {
    final s = analytics.summarise([for (var i = 0; i < 20; i++) summary()]);
    final bus = s.recommendations.firstWhere((r) => r.kind == RecommendationKind.busFrequency);
    expect(bus.title, 'Increase bus frequency: Guindy → Velachery');
    expect(bus.priority, Priority.high);
  });

  test('copes with no trips', () {
    final s = analytics.summarise(const []);
    expect(s.totalTrips, 0);
    expect(s.peakHours, isEmpty);
    expect(s.recommendations, isEmpty);
  });
}
