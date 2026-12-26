import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/data/demo_data.dart';
import 'package:yathri/features/government/domain/district.dart';
import 'package:yathri/features/government/domain/district_traffic.dart';
import 'package:yathri/features/government/domain/traffic_filter.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';

import '../fixtures.dart';

void main() {
  final chennai = District.byId('chennai')!;

  group('congestion', () {
    // 80 trips at 20 km/h and 20 at 40 km/h, so a clear road is 40 km/h.
    final slow = [for (var i = 0; i < 80; i++) summary(km: 10, minutes: 30)];
    final fast = [for (var i = 0; i < 20; i++) summary(km: 10, minutes: 15)];
    final model = CongestionModel.learn([...slow, ...fast]);

    test('is measured against the clear-road speed of similar trips', () {
      expect(model.delay(slow), closeTo(1.0, 1e-9));
      expect(CongestionLevel.of(model.delay(slow)!), CongestionLevel.severe);
      expect(model.delay(fast), closeTo(0, 1e-9));
      expect(CongestionLevel.of(model.delay(fast)!), CongestionLevel.free);
    });

    test('is not reported for fewer than five trips', () {
      expect(model.delay(slow.take(4)), isNull);
      expect(CongestionModel.averageKmh(slow.take(4)), isNull);
    });

    test('ignores people who are not in traffic', () {
      final walks = [for (var i = 0; i < 30; i++) summary(mode: TransportMode.walking, km: 2)];
      expect(model.delay(walks), isNull);
      expect(CongestionModel.averageKmh(walks), isNull);
    });

    test('is unknown until there is enough to compare with', () {
      expect(CongestionModel.learn(slow.take(19)).delay(slow), isNull);
    });

    test('average speed is distance over time', () {
      expect(CongestionModel.averageKmh(slow), closeTo(20, 1e-9));
    });
  });

  test('district figures count every trip that starts or ends there', () {
    final trips = [
      for (var i = 0; i < 10; i++) summary(),
      for (var i = 0; i < 6; i++) summary(from: salem, to: guindy, km: 340, minutes: 360),
      for (var i = 0; i < 4; i++) summary(from: guindy, to: salem, km: 340, minutes: 360),
    ];
    final districts = DistrictTrafficBuilder.build(trips, CongestionModel.learn(trips));

    expect(districts, hasLength(38));
    expect(districts.first.district, chennai);
    expect(districts.first.trips, 20);
    expect(districts.first.inbound, 6);
    expect(districts.first.outbound, isNull, reason: 'only four trips left the district');
    expect(districts.first.netMovement, isNull);
    expect(districts.firstWhere((d) => d.district.id == 'salem').trips, 10);
    expect(districts.where((d) => d.hasData), hasLength(2));
  });

  test('heat shows areas in the district with at least five trips', () {
    final cells = DistrictTrafficBuilder.heat([
      for (var i = 0; i < 10; i++) summary(),
      for (var i = 0; i < 4; i++) summary(from: guindy, to: egmore),
      for (var i = 0; i < 6; i++) summary(from: salem, to: salem),
    ], chennai);
    expect({for (final c in cells) c.zone: c.weight}, {guindy: 14, velachery: 10});
    expect(cells.first.zone, guindy);
  });

  test('sample data reaches every district', () {
    final trips = DemoData.generate();
    final districts = DistrictTrafficBuilder.build(trips, CongestionModel.learn(trips));
    expect([for (final d in districts) if (!d.hasData) d.district.name], isEmpty);
  });

  test('the scale is the busiest place at any time, so quiet hours stay pale', () {
    final trips = [
      for (var i = 0; i < 12; i++) summary(at: DateTime(2026, 12, 21, 9)),
      for (var i = 0; i < 6; i++) summary(at: DateTime(2026, 12, 21, 14)),
    ];
    const all = TrafficFilter();
    expect(DistrictTrafficBuilder.busiest(trips, all, district: chennai), 18);
    expect(DistrictTrafficBuilder.busiest(trips, all.withHour(14), district: chennai), 12);
    expect(DistrictTrafficBuilder.busiest(trips, all.withDayPart(DayPart.afternoon)), 12);
  });
}
