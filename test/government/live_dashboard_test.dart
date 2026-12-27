import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/data/gov_trip_uploader.dart';
import 'package:yathri/features/government/providers/admin_providers.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';

import '../fake_database.dart';
import '../fixtures.dart';

class _Officer extends Fake implements User {}

void main() {
  test('an open dashboard follows trips as phones send them', () async {
    final db = FakeDatabase();
    final region = await loadRegion(tamilNadu);
    final phone = FirebaseGovTripUploader(db);
    final now = tamilNadu.clock.now();
    final thisHour = DateTime(now.year, now.month, now.day, now.hour);
    Future<void> send(int trips) async {
      for (var i = 0; i < trips; i++) {
        await phone.upload(tamilNadu, summary(at: thisHour));
      }
    }

    final portal = ProviderContainer(overrides: [
      regionProvider.overrideWithValue(region),
      portalDatabaseProvider.overrideWithValue(db),
      adminUserProvider.overrideWith((ref) => Stream.value(_Officer())),
    ]);
    addTearDown(portal.dispose);
    final chennai = region.byId('chennai')!;
    for (final p in [
      dailyOverviewProvider,
      mobilitySummaryProvider,
      areaTrafficProvider(null),
      areaTodayProvider(0),
      areaDetailProvider(chennai),
    ]) {
      portal.listen(p, (_, _) {});
    }

    await send(6);
    // New trips are shown at most every three seconds.
    await Future<void>.delayed(const Duration(milliseconds: 3300));
    expect(portal.read(dailyOverviewProvider).value!.today.trips, 6);
    expect(portal.read(dailyOverviewProvider).value!.peakHour, thisHour.hour);
    expect(portal.read(mobilitySummaryProvider).value!.totalTrips, 6);
    expect(portal.read(areaTodayProvider(0))[chennai], 6);
    expect(portal.read(areaDetailProvider(chennai)).heat.map((c) => c.weight), [6, 6]);

    await send(4);
    await Future<void>.delayed(const Duration(milliseconds: 3300));
    expect(portal.read(dailyOverviewProvider).value!.today.trips, 10);
    expect(portal.read(mobilitySummaryProvider).value!.totalTrips, 10);
    expect(portal.read(areaTrafficProvider(null)).first.trips, 10);
    expect(portal.read(areaDetailProvider(chennai)).heat.map((c) => c.weight), [10, 10]);
  });
}
