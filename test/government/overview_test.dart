import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/domain/area_traffic.dart';
import 'package:yathri/features/government/domain/daily_overview.dart';
import 'package:yathri/features/government/domain/region.dart';
import 'package:yathri/features/government/domain/travel_totals.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';

import '../fixtures.dart';

void main() {
  final now = DateTime(2026, 12, 21, 14);
  DateTime at(int day, int hour) => DateTime(2026, 12, day, hour);
  final trips = [
    for (var i = 0; i < 8; i++) summary(at: at(21, 9), km: 10, minutes: 30),
    for (var i = 0; i < 3; i++) summary(at: at(21, 13), km: 10, minutes: 30),
    for (var i = 0; i < 6; i++) summary(at: at(20, 9), mode: TransportMode.bus, km: 10, minutes: 60),
    for (var i = 0; i < 9; i++) summary(at: at(20, 18)),
    for (var i = 0; i < 4; i++) summary(at: at(19, 9)),
  ];
  late Region region;
  late DailyOverview overview;
  setUpAll(() async {
    region = await loadRegion(tamilNadu);
    overview = DailyOverview.build(trips, CongestionModel.learn(trips), now, region);
  });

  test('compares today with yesterday up to the same hour', () {
    expect(overview.today.trips, 11);
    expect(overview.yesterday.trips, 6, reason: 'the nine evening trips have not had their turn yet');
  });

  test('leaves the hour in progress out of the comparison', () {
    final later = DailyOverview.build([
      ...trips,
      for (var i = 0; i < 2; i++) summary(at: at(21, 14)),
      for (var i = 0; i < 7; i++) summary(at: at(20, 14)),
    ], CongestionModel.learn(trips), now, region);
    expect(later.today.trips, 13);
    expect([later.finished.trips, later.yesterday.trips], [11, 6]);
  });

  test('works out the headline figures', () {
    expect(overview.today.avgMinutes, closeTo(30, 1e-9));
    expect(overview.today.speedKmh, closeTo(20, 1e-9));
    expect(overview.today.co2Kg, closeTo(11 * 10 * 0.170, 1e-9));
    expect(overview.yesterday.publicShare, 1);
    expect(overview.peakHour, 9);
  });

  test('hides hours and days under five trips', () {
    expect(overview.hourlyToday[9], 8);
    expect(overview.hourlyToday[13], 0);
    expect([for (final (_, n) in overview.lastDays) n], [0, 0, 0, 0, 0, 15, 11]);
  });

  test('shows nothing for fewer than five trips', () {
    final few = TravelTotals.of(trips.take(4), CongestionModel.learn(trips));
    expect(few.hasData, isFalse);
    expect(few.avgKm, isNull);
    expect(few.co2Kg, 0);
  });

  test('groups months and drops quiet ones', () {
    final months = monthlyTotals([
      for (var i = 0; i < 5; i++) summary(at: DateTime(2026, 11, 3)),
      for (var i = 0; i < 4; i++) summary(at: DateTime(2026, 10, 3)),
      ...trips,
    ], CongestionModel.learn(trips));
    expect([for (final (m, t) in months) (m.month, t.trips)], [(11, 5), (12, 30)]);
  });
}
