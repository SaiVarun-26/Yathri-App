import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/government/data/gov_trip_reader.dart';
import 'package:yathri/features/government/data/gov_trip_uploader.dart';
import 'package:yathri/features/government/domain/data_source.dart';
import 'package:yathri/features/government/domain/incoming_trip.dart';
import 'package:yathri/features/government/domain/region.dart';
import 'package:yathri/features/government/domain/traffic_filter.dart';
import 'package:yathri/features/government/providers/admin_providers.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/government/services/government_sharing_service.dart';
import 'package:yathri/features/transparency/data/transparency_repository.dart';

import '../fake_database.dart';
import '../fixtures.dart';

class _Officer extends Fake implements User {}

void main() {
  late FakeDatabase db;
  late bool databaseUsed;
  late Region region;
  late Area chennai;
  setUpAll(() async {
    region = await loadRegion(tamilNadu);
    chennai = region.byId('chennai')!;
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = FakeDatabase();
    databaseUsed = false;
  });

  /// An open dashboard: the title bar and the page of [pages] keep watching.
  ProviderContainer open(DataSource source, [List<ProviderListenable<Object?>> pages = const []]) {
    final portal = ProviderContainer(overrides: [
      startSourceProvider.overrideWithValue(source),
      officerProvider.overrideWithValue(officer()),
      regionProvider.overrideWithValue(region),
      portalDatabaseProvider.overrideWith((ref) {
        databaseUsed = true;
        return db;
      }),
      adminUserProvider.overrideWith((ref) => Stream.value(_Officer())),
    ]);
    addTearDown(portal.dispose);
    for (final p in [liveStatusProvider, adminSnapshotProvider, filteredTripsProvider, ...pages]) {
      portal.listen(p, (_, _) {});
    }
    return portal;
  }

  DateTime thisHour() {
    final now = tamilNadu.clock.now();
    return DateTime(now.year, now.month, now.day, now.hour);
  }

  Future<void> send(int trips) async {
    for (var i = 0; i < trips; i++) {
      await FirebaseGovTripUploader(db).upload(tamilNadu, summary(at: thisHour()));
    }
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));

  /// New trips are shown at most every three seconds.
  Future<void> nextUpdate() => Future<void>.delayed(const Duration(milliseconds: 3300));

  test('an open dashboard follows trips as phones send them', () async {
    final portal = open(DataSource.live, [
      dailyOverviewProvider,
      mobilitySummaryProvider,
      areaTrafficProvider(null),
      areaTodayProvider(0),
      areaDetailProvider(chennai),
      monthlyTrendProvider,
    ]);

    await send(6);
    await nextUpdate();
    expect(portal.read(dailyOverviewProvider).value!.today.trips, 6);
    expect(portal.read(dailyOverviewProvider).value!.week, 6);
    expect(portal.read(dailyOverviewProvider).value!.peakHour, thisHour().hour);
    expect(portal.read(mobilitySummaryProvider).value!.totalTrips, 6);
    expect(portal.read(areaTodayProvider(0))[chennai], 6);
    expect(portal.read(areaDetailProvider(chennai)).heat.map((c) => c.weight), [6, 6]);
    expect(portal.read(monthlyTrendProvider).value!.months.last.$2.trips, 6);

    await send(4);
    await nextUpdate();
    expect(portal.read(dailyOverviewProvider).value!.today.trips, 10);
    expect(portal.read(mobilitySummaryProvider).value!.totalTrips, 10);
    expect(portal.read(areaTrafficProvider(null)).first.trips, 10);
    expect(portal.read(areaDetailProvider(chennai)).heat.map((c) => c.weight), [10, 10]);
    expect(portal.read(monthlyTrendProvider).value!.months.last.$2.trips, 10);
  });

  test('a journey on a phone becomes the latest trip on the dashboard', () async {
    final portal = open(DataSource.live);
    await settle();
    IncomingTrip? latest() => portal.read(recentSnapshotProvider).value!.latest;
    expect(latest(), isNull);

    final before = DateTime.now();
    final now = DateTime.now().toUtc();
    await GovernmentSharingService(
      transparency: TransparencyRepository(),
      uploader: FirebaseGovTripUploader(db),
    ).process(trip(start: now), consented: true);
    await nextUpdate();

    final (path, _) = db.writes.single;
    expect(latest()!.id, path.split('/').last);
    expect(latest()!.receivedAt!.isBefore(before), isFalse);
    expect(latest()!.trip.originZone, guindy);
    expect(region.nameOf(latest()!.trip.originZone), 'Guindy');
  });

  test('monthly figures join older months to the live ones without counting twice', () async {
    final today = thisHour();
    for (final daysAgo in [0, 10, 29, 30, 60, 200, 500]) {
      for (var i = 0; i < 5; i++) {
        await FirebaseGovTripUploader(db)
            .upload(tamilNadu, summary(at: DateTime(today.year, today.month, today.day - daysAgo, 9)));
      }
    }
    final portal = open(DataSource.live, [monthlyTrendProvider]);
    await settle();
    final months = portal.read(monthlyTrendProvider).value!.months;
    expect(months.fold(0, (a, m) => a + m.$2.trips), 30, reason: 'all but the oldest, once each');
  });

  group('the switch', () {
    test('sample data never touches Firebase', () async {
      await send(6);
      final portal = open(DataSource.sample, [
        dailyOverviewProvider,
        areaTrafficProvider(null),
        monthlyTrendProvider,
        advisoriesProvider,
      ]);
      portal.read(trafficFilterProvider.notifier).setCustomDates(DateTime(2026, 11), DateTime(2026, 11, 9));
      await settle();
      expect(portal.read(dailyOverviewProvider).value!.today.trips, greaterThan(100));
      expect(databaseUsed, isFalse);
      expect(db.listening, isEmpty);
      expect(portal.read(liveStatusProvider), isNull);
      expect(portal.read(advisoriesPublisherProvider), isNull);
    });

    test('live data shows nothing of the sample, even before the first answer', () async {
      final portal = open(DataSource.sample, [dailyOverviewProvider, monthlyTrendProvider, areaTrafficProvider(null)]);
      await settle();
      final seen = <int?>[];
      portal.listen(recentSnapshotProvider, (_, s) => seen.add(s.value?.trips.length));

      portal.read(dataSourceProvider.notifier).choose(DataSource.live);
      expect(portal.read(recentSnapshotProvider).value, isNull);
      expect(portal.read(dailyOverviewProvider).value, isNull);
      expect(portal.read(monthlyTrendProvider).value, isNull);
      expect(portal.read(areaTrafficProvider(null)).any((a) => a.hasData), isFalse);

      await send(6);
      await nextUpdate();
      expect(portal.read(dailyOverviewProvider).value!.today.trips, 6);
      expect(seen.nonNulls, everyElement(lessThanOrEqualTo(6)));
    });

    test('going back to sample data closes every listener at once', () async {
      await send(6);
      final portal = open(DataSource.live, [advisoriesProvider, monthlyTrendProvider]);
      portal.read(trafficFilterProvider.notifier).setCustomDates(DateTime(2026, 11), DateTime(2026, 11, 9));
      await settle();
      expect(db.listening, hasLength(4), reason: 'the last 30 days, the chosen dates, notices and the connection');

      portal.read(dataSourceProvider.notifier).choose(DataSource.sample);
      expect(portal.read(recentSnapshotProvider).value!.trips.length, greaterThan(1000));
      expect(portal.read(recentSnapshotProvider).value!.latest, isNull);
      await settle();
      expect(db.listening, isEmpty);
    });

    test('keeps the filters and the open area', () async {
      final portal = open(DataSource.sample);
      portal.read(trafficFilterProvider.notifier).setDayPart(DayPart.evening);
      portal.read(selectedAreaProvider.notifier).select(chennai);
      portal.read(dataSourceProvider.notifier).choose(DataSource.live);
      await settle();
      expect(portal.read(trafficFilterProvider).dayPart, DayPart.evening);
      expect(portal.read(selectedAreaProvider), chennai);
    });

    test('starts on sample data while developing and live data in a release', () {
      expect(DataSource.choose('', release: false), DataSource.sample);
      expect(DataSource.choose('', release: true), DataSource.live);
      expect(DataSource.choose('sample', release: true), DataSource.sample);
      expect(DataSource.choose('live', release: false), DataSource.live);
      expect(() => DataSource.choose('Live', release: true), throwsArgumentError);
    });
  });

  group('the status', () {
    test('follows the connection and the first trip', () async {
      final portal = open(DataSource.live);
      final seen = <LiveStatus?>[];
      portal.listen(liveStatusProvider, (_, s) => seen.add(s), fireImmediately: true);
      await settle();
      await send(1);
      await nextUpdate();
      db.online = false;
      await settle();
      db.online = true;
      await settle();
      expect(seen, [
        LiveStatus.connecting,
        LiveStatus.waiting,
        LiveStatus.connected,
        LiveStatus.offline,
        LiveStatus.connected,
      ]);
    });

    test('a quiet month is not mistaken for a region without trips', () async {
      await FirebaseGovTripUploader(db).upload(tamilNadu, summary(at: DateTime(2026, 1, 5, 9)));
      final portal = open(DataSource.live);
      await settle();
      expect(portal.read(recentSnapshotProvider).value!.trips, isEmpty);
      expect(portal.read(noTripsYetProvider), isFalse);
      expect(portal.read(liveStatusProvider), LiveStatus.connected);
    });

    test('a slow start only counts as offline after a while', () async {
      db.online = false;
      final seen = <DatabaseLink>[];
      final sub = GovTripReader(db, region).link(patience: const Duration(milliseconds: 200)).listen(seen.add);
      await settle();
      expect(seen, [DatabaseLink.connecting]);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(seen, [DatabaseLink.connecting, DatabaseLink.offline]);
      db.online = true;
      await settle();
      expect(seen.last, DatabaseLink.online);
      await sub.cancel();
      expect(db.listening, isEmpty);
    });
  });

  group('the latest trip', () {
    final at8 = summary(at: DateTime(2026, 12, 27, 8));
    final at11 = summary(at: DateTime(2026, 12, 27, 11));
    final noon = DateTime(2026, 12, 27, 12);

    test('has no arrival time if it was already there', () {
      final latest = ArrivalLog().update({'a': at11, 'b': at8}, noon)!;
      expect((latest.id, latest.receivedAt), ('a', null));
    });

    test('is the last to arrive, even from an earlier journey', () {
      final log = ArrivalLog()..update({'a': at11}, noon);
      final latest = log.update({'a': at11, 'b': at8}, noon)!;
      expect((latest.id, latest.receivedAt), ('b', noon));
      expect(log.update({'a': at11, 'b': at8}, noon.add(const Duration(minutes: 5))), same(latest));
    });

    test('goes when its record is deleted', () {
      final log = ArrivalLog()..update({'a': at8}, noon);
      log.update({'a': at8, 'b': at11}, noon);
      expect(log.update({'a': at8}, noon)!.id, 'a');
      expect(log.update({}, noon), isNull);
    });
  });
}
