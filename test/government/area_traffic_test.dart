import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/data/demo_data.dart';
import 'package:yathri/features/government/domain/area_traffic.dart';
import 'package:yathri/features/government/domain/region.dart';
import 'package:yathri/features/government/domain/traffic_filter.dart';
import 'package:yathri/features/government/regions/regions.dart';
import 'package:yathri/features/government/regions/sri_lanka.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';
import 'package:yathri/features/trips/domain/zone.dart';

import '../fixtures.dart';

void main() {
  late Region region;
  late Area chennai;
  setUpAll(() async {
    region = await loadRegion(tamilNadu);
    chennai = region.byId('chennai')!;
  });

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
    final districts = AreaTrafficBuilder.build(trips, CongestionModel.learn(trips), region);

    expect(districts, hasLength(38));
    expect(districts.first.area, chennai);
    expect(districts.first.trips, 20);
    expect(districts.first.inbound, 6);
    expect(districts.first.outbound, isNull, reason: 'only four trips left the district');
    expect(districts.first.netMovement, isNull);
    expect(districts.first.peakHour, 9);
    expect(districts.firstWhere((d) => d.area.id == 'salem').trips, 10);
    expect(districts.where((d) => d.hasData), hasLength(2));
  });

  test('heat shows areas in the district with at least five trips', () {
    final cells = AreaTrafficBuilder.heat([
      for (var i = 0; i < 10; i++) summary(),
      for (var i = 0; i < 4; i++) summary(from: guindy, to: egmore),
      for (var i = 0; i < 6; i++) summary(from: salem, to: salem),
    ], region, chennai);
    expect({for (final c in cells) c.zone: c.weight}, {guindy: 14, velachery: 10});
    expect(cells.first.zone, guindy);
  });

  test('sample data reaches every area of every region, and stays inside it', () async {
    for (final config in Regions.all) {
      final place = await loadRegion(config);
      final trips = DemoData.generate(place);
      final areas = AreaTrafficBuilder.build(trips, CongestionModel.learn(trips), place);
      expect([for (final a in areas) if (!a.hasData) a.area.name], isEmpty, reason: config.name);
      final outside = trips.where((t) => !place.contains(t.originZone) || !place.contains(t.destinationZone)).length;
      expect(outside / trips.length, lessThan(0.03), reason: config.name);
    }
  });

  test('a province counts the trips of its districts, once each', () async {
    final lanka = await loadRegion(sriLanka);
    final gampaha = Zone.fromLatLng(7.0897, 79.9925);
    final trips = [
      for (var i = 0; i < 7; i++) summary(from: colombo, to: gampaha),
      for (var i = 0; i < 5; i++) summary(from: colombo, to: kandy),
    ];
    final model = CongestionModel.learn(trips);
    final provinces = AreaTrafficBuilder.build(trips, model, lanka, areas: lanka.childrenOf(null));
    expect(provinces, hasLength(9));
    expect((provinces.first.area.name, provinces.first.trips), ('Western', 12));
    expect((provinces.first.inbound, provinces.first.outbound), (0, 5));

    final western = AreaTrafficBuilder.build(trips, model, lanka, areas: lanka.childrenOf(lanka.byId('western')));
    expect([for (final a in western) (a.area.name, a.trips)], [('Colombo', 12), ('Gampaha', 7), ('Kalutara', 0)]);
    expect(western.first.outbound, 12);

    const all = TrafficFilter();
    expect(AreaTrafficBuilder.busiest(trips, all, lanka), 12);
    expect(AreaTrafficBuilder.busiest(trips, all, lanka, inside: lanka.byId('central')), 5);
    expect(AreaTrafficBuilder.busiest(trips, all, lanka, inside: lanka.byId('gampaha')), 7);
  });

  test('the scale is the busiest place at any time, so quiet hours stay pale', () {
    final trips = [
      for (var i = 0; i < 12; i++) summary(at: DateTime(2026, 12, 21, 9)),
      for (var i = 0; i < 6; i++) summary(at: DateTime(2026, 12, 21, 14)),
    ];
    const all = TrafficFilter();
    expect(AreaTrafficBuilder.busiest(trips, all, region, inside: chennai), 18);
    expect(AreaTrafficBuilder.busiest(trips, all.withHour(14), region, inside: chennai), 12);
    expect(AreaTrafficBuilder.busiest(trips, all.withDayPart(DayPart.afternoon), region), 12);
  });
}
