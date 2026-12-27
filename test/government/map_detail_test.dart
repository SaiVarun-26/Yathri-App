import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/domain/area_traffic.dart';
import 'package:yathri/features/government/domain/area_trend.dart';
import 'package:yathri/features/government/domain/mobility_analytics.dart';
import 'package:yathri/features/government/domain/region.dart';
import 'package:yathri/features/government/domain/traffic_filter.dart';
import 'package:yathri/features/government/presentation/portal_theme.dart';
import 'package:yathri/features/government/presentation/widgets/area_paths.dart';
import 'package:yathri/features/government/presentation/widgets/heat_layer.dart';
import 'package:yathri/features/government/presentation/widgets/portal_charts.dart';
import 'package:yathri/features/government/presentation/widgets/portal_table.dart';
import 'package:yathri/features/government/presentation/widgets/portal_widgets.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/trips/domain/zone.dart';

import '../fixtures.dart';

void main() {
  late Region region;
  late Area chennai;
  setUpAll(() async {
    region = await loadRegion(tamilNadu);
    chennai = region.byId('chennai')!;
  });

  group('the heatmap seen from far away', () {
    // Three neighbouring zones, none of which reaches five trips alone.
    final trips = [
      for (final (lng, n) in [(80.213, 3), (80.223, 2), (80.233, 1)])
        for (var i = 0; i < n; i++) summary(from: Zone.fromLatLng(13.008, lng), to: Zone.fromLatLng(13.008, lng)),
    ];

    test('counts zones together once they are a group', () {
      expect(AreaTrafficBuilder.heat(trips, region, chennai), isEmpty);
      final cell = AreaTrafficBuilder.heat(trips, region, null, block: 10).single;
      expect(cell.weight, 6);
      expect(cell.zone.centerLat, closeTo(13.055, 1e-9));
      expect(cell.zone.centerLng, closeTo(80.255, 1e-9));
      expect(AreaTrafficBuilder.busiest(trips, const TrafficFilter(), region, block: 10), 6);
    });

    test('still hides groups under five', () {
      expect(AreaTrafficBuilder.heat(trips.take(4).toList(), region, null, block: 10), isEmpty);
    });
  });

  test('boundaries made for drawing hold the same places as the region', () {
    final paths = AreaPaths(region);
    for (final (zone, home) in [(guindy, chennai), (salem, region.byId('salem')!)]) {
      final (lat, lng) = (zone.centerLat, zone.centerLng);
      expect(paths.contains(paths.of(home), lat, lng), isTrue);
      expect(paths.contains(paths.of(null), lat, lng), isTrue);
      expect(paths.contains(paths.of(home == chennai ? region.byId('salem') : chennai), lat, lng), isFalse);
      expect(paths.contains(paths.outside(home), lat, lng), isFalse);
      expect(paths.contains(paths.outside(null), lat, lng), isFalse);
    }
    // Bengaluru, in the next state.
    expect(paths.contains(paths.of(null), 12.97, 77.59), isFalse);
    expect(paths.contains(paths.outside(null), 12.97, 77.59), isTrue);
  });

  group('the density surface', () {
    DensityField field(List<HeatCell> cells, {double strength = 1}) =>
        DensityField.of(cells, spread: 1100, strength: strength)!;
    int opacity(DensityField f, double lat, double lng) {
      final x = ((lng - f.west) / f.step).round();
      final y = ((f.north - Mercator.fromLat(lat)) / f.step).round();
      return f.pixels[(y * f.width + x) * 4 + 3];
    }

    final one = HeatCell(guindy, 40);
    final next = HeatCell(Zone(guindy.latIndex, guindy.lngIndex + 2), 40);

    test('is strongest at the busiest zone and clear at its edge', () {
      final f = field([one]);
      expect(opacity(f, guindy.centerLat, guindy.centerLng), greaterThan(180));
      expect(f.pixels[3], 0);
    });

    test('joins neighbouring zones instead of drawing each', () {
      final f = field([one, next]);
      final between = opacity(f, guindy.centerLat, guindy.centerLng + 0.01);
      expect(between, greaterThanOrEqualTo(opacity(f, guindy.centerLat, guindy.centerLng)));
    });

    test('is fainter in a quiet hour, and nothing without trips', () {
      final quiet = opacity(field([one], strength: 0.05), guindy.centerLat, guindy.centerLng);
      expect(quiet, inInclusiveRange(1, 120));
      expect(DensityField.of(const [], spread: 1100, strength: 1), isNull);
    });
  });

  test('the trend counts whole days and compares hours that are over', () {
    final now = DateTime(2026, 12, 21, 14);
    final trend = AreaTrend.of([
      for (var i = 0; i < 6; i++) summary(at: DateTime(2026, 12, 21, 9)),
      for (var i = 0; i < 9; i++) summary(at: DateTime(2026, 12, 21, 14)),
      for (var i = 0; i < 5; i++) summary(at: DateTime(2026, 12, 20, 8)),
      for (var i = 0; i < 7; i++) summary(at: DateTime(2026, 12, 20, 20)),
      for (var i = 0; i < 4; i++) summary(at: DateTime(2026, 12, 19, 8)),
      for (var i = 0; i < 8; i++) summary(at: DateTime(2026, 12, 14, 8)),
      for (var i = 0; i < 8; i++) summary(at: DateTime(2026, 12, 20, 8), from: salem, to: salem),
    ], region, chennai, now);
    expect(trend.days, [0, 0, 0, 0, 0, 12, 15], reason: 'the four are hidden, the 14th is over a week ago');
    expect(trend.change, closeTo(0.2, 1e-9), reason: 'six against five, before 2 pm');
    expect(AreaTrend.of([for (var i = 0; i < 4; i++) summary(at: now)], region, chennai, now).change, isNull);
  });

  test('changes read the same everywhere', () {
    expect(signedPercent(0.052), '+5.2%');
    expect(signedPercent(-0.004), '−0.4%');
    expect(signedPercent(0.0002), '0.0%');
    expect(changeText(10, 0), isNull);
  });

  test('chart scales end on round numbers that fit the data', () {
    expect([for (final n in [0, 5, 47, 100, 163, 9001]) niceCeiling(n)], [4, 6, 60, 100, 200, 10000]);
  });

  testWidgets('a table sorts by a column and finds a row', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: PortalTheme.data,
      home: Scaffold(
        body: PortalTable(
          name: 'test',
          sortBy: 1,
          search: 'Find a district',
          columns: const [PortalColumn('District', numeric: false), PortalColumn('Trips')],
          rows: const [
            PortalTableRow(cells: ['Salem', '9'], values: ['Salem', 9]),
            PortalTableRow(cells: ['Theni', 'Under 5'], values: ['Theni', null]),
            PortalTableRow(cells: ['Chennai', '120'], values: ['Chennai', 120]),
          ],
        ),
      ),
    ));
    List<String> order() {
      final names = ['Salem', 'Theni', 'Chennai'].where((n) => find.text(n).evaluate().isNotEmpty).toList();
      return names..sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy));
    }

    expect(order(), ['Chennai', 'Salem', 'Theni']);
    await tester.tap(find.text('Trips'));
    await tester.pump();
    expect(order(), ['Salem', 'Chennai', 'Theni'], reason: 'places without a figure stay last');
    await tester.tap(find.text('District'));
    await tester.pump();
    expect(order(), ['Chennai', 'Salem', 'Theni']);

    await tester.enterText(find.byType(TextField), 'sal');
    await tester.pump();
    expect(order(), ['Salem']);
    expect(find.text('1 of 3 rows'), findsOneWidget);
  });
}
