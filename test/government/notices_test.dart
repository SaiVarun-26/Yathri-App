import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/alerts/data/firebase_alerts_repository.dart';
import 'package:yathri/features/alerts/domain/local_alert.dart';
import 'package:yathri/features/analytics/providers/analytics_providers.dart';
import 'package:yathri/features/government/regions/regions.dart';
import 'package:yathri/features/trips/domain/trip.dart';
import 'package:yathri/features/trips/providers/trip_providers.dart';

import '../fake_database.dart';
import '../fixtures.dart';

void main() {
  setUpAll(useRegionFiles);

  test('a phone shows the notices of the region it is in', () async {
    final db = FakeDatabase();
    for (final region in Regions.all) {
      await FirebaseAlertsRepository(db, region).publish(
        type: AlertType.weather,
        title: region.name,
        message: 'Heavy rain',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      );
    }

    Future<Set<String>> shownAfter(List<Trip> trips) async {
      final phone = ProviderContainer(overrides: [
        tripListProvider.overrideWithValue(trips),
        alertsProvider.overrideWith((ref, region) => FirebaseAlertsRepository(db, region).watch()),
      ]);
      addTearDown(phone.dispose);
      phone.listen(activeAlertsProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return {for (final a in phone.read(activeAlertsProvider)) a.title};
    }

    expect(await shownAfter([]), {'Tamil Nadu', 'Sri Lanka'}, reason: 'before the first trip it could be either');
    expect(await shownAfter([trip()]), {'Tamil Nadu'});
    expect(await shownAfter([trip(from: guindy, to: colombo), trip()]), {'Sri Lanka'}, reason: 'the newest trip');
    expect(await shownAfter([trip(from: bengaluru, to: bengaluru)]), isEmpty);
  });
}
