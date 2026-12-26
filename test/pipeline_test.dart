import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/alerts/data/firebase_alerts_repository.dart';
import 'package:yathri/features/alerts/domain/local_alert.dart';
import 'package:yathri/features/government/data/active_phones.dart';
import 'package:yathri/features/government/data/gov_trip_reader.dart';
import 'package:yathri/features/government/data/gov_trip_uploader.dart';
import 'package:yathri/features/government/domain/daily_overview.dart';
import 'package:yathri/features/government/domain/district.dart';
import 'package:yathri/features/government/domain/district_traffic.dart';
import 'package:yathri/features/government/services/active_day_counter.dart';
import 'package:yathri/features/government/services/government_sharing_service.dart';
import 'package:yathri/features/rewards/data/offers_repository.dart';
import 'package:yathri/features/transparency/data/transparency_repository.dart';
import 'package:yathri/features/trips/data/trip_dto.dart';
import 'package:yathri/features/trips/data/trip_remote_source.dart';

import 'fake_database.dart';
import 'fixtures.dart';

/// Runs the app's real repositories against an in-memory database, from a
/// finished trip on a phone to the figures on the Government dashboard.
void main() {
  late FakeDatabase db;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = FakeDatabase();
  });

  GovernmentSharingService phone() => GovernmentSharingService(
        transparency: TransparencyRepository(),
        uploader: FirebaseGovTripUploader(db),
        counter: ActiveDayCounter(FirebaseActivePhones(db)),
      );

  test('a trip travels from the phone to the dashboard', () async {
    final service = phone();
    for (var i = 0; i < 6; i++) {
      await service.process(trip(), consented: true);
    }

    final snapshot = await GovTripReader(db).load(from: DateTime(2026, 12, 27));
    expect(snapshot.trips, hasLength(6));

    final now = DateTime(2026, 12, 27, 10);
    final model = CongestionModel.learn(snapshot.trips);
    final overview = DailyOverview.build(snapshot.trips, model, now);
    expect(overview.today.trips, 6);
    expect(overview.today.avgKm, 8.5);
    expect(overview.peakHour, 9);
    final busiest = DistrictTrafficBuilder.build(snapshot.trips, model).first;
    expect(busiest.district, District.byId('chennai'));
    expect(busiest.trips, 6);
  });

  test('only the agreed fields ever reach the server', () async {
    await phone().process(trip(), consented: true);
    final (path, record) = db.writes.first;
    expect(path, matches(RegExp(r'^gov/trips/[0-9a-f]{8}-[0-9a-f-]{27}$')));
    expect(record, {
      'originZone': '1300_8021',
      'destinationZone': '1297_8022',
      'mode': 'bus',
      'distanceKm': 8.5,
      'hour': DateTime.utc(2026, 12, 27, 3, 30).millisecondsSinceEpoch,
      'durationMin': 20,
    });
    expect(db.writes, hasLength(2), reason: 'the trip, and one added to the daily total');
    expect(db.writes.last.$1, 'gov/active/20261227');
  });

  test('a phone is counted once a day however many trips it shares', () async {
    final first = await phone().process(trip(), consented: true);
    await phone().process(trip(), consented: true);
    await phone().process(trip(start: DateTime.utc(2026, 12, 28, 4)), consented: true);
    expect(await FirebaseActivePhones(db).watch().first, {DateTime(2026, 12, 27): 1, DateTime(2026, 12, 28): 1});
    expect(first.logs.map((l) => l.title), contains('Counted once for 27 Dec'));
  });

  test('nothing is sent without consent', () async {
    await phone().process(trip(), consented: false);
    expect(db.writes, isEmpty);
  });

  test('nothing is queued while offline', () async {
    db.online = false;
    final result = await phone().process(trip(), consented: true);
    expect(result.trip.sharedWithGovernment, isFalse);
    expect(db.writes, isEmpty);
  });

  test('the dashboard updates by itself and respects its dates', () async {
    final counts = <int>[];
    final sub = GovTripReader(db)
        .watch(from: DateTime(2026, 12, 27), to: DateTime(2026, 12, 28))
        .listen((s) => counts.add(s.trips.length));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await phone().process(trip(), consented: true);
    await phone().process(trip(start: DateTime.utc(2026, 12, 25, 4)), consented: true);
    await Future<void>.delayed(const Duration(milliseconds: 3300));
    await sub.cancel();
    expect(counts, [0, 1]);
  });

  test('one bad record does not hide the others', () async {
    await phone().process(trip(), consented: true);
    db.write('gov/trips/broken', {'hour': DateTime.utc(2026, 12, 27, 5).millisecondsSinceEpoch, 'originZone': 7});
    final snapshot = await GovTripReader(db).load(from: DateTime(2026, 12, 27));
    expect(snapshot.trips, hasLength(1));
  });

  test('says when there are more trips than it loads', () async {
    for (var i = 0; i < 3; i++) {
      await phone().process(trip(), consented: true);
    }
    final snapshot = await GovTripReader(db, limit: 2).load(from: DateTime(2026, 12, 27));
    expect(snapshot.trips, hasLength(2));
    expect(snapshot.truncated, isTrue);
  });

  test('the private backup saves, restores and deletes, without a route', () async {
    final remote = FirebaseTripRemoteSource(db);
    await remote.upsert('me', TripDto.fromDomain(trip()));
    final back = (await remote.fetchAll('me'))['trip-id-1']!;
    expect(back.route, isEmpty);
    expect(back.toRemoteJson(), TripDto.fromDomain(trip()).toRemoteJson());
    await remote.deleteAll('me');
    expect(await remote.fetchAll('me'), isEmpty);
  });

  test('an advisory reaches citizens and can be withdrawn', () async {
    final alerts = FirebaseAlertsRepository(db);
    await alerts.publish(
      type: AlertType.weather,
      title: 'Heavy rain',
      message: 'Avoid low roads.',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
    );
    final seen = (await alerts.watch().first).single;
    expect(seen.title, 'Heavy rain');
    expect(seen.type, AlertType.weather);
    expect(seen.isActive(DateTime.now()), isTrue);
    await alerts.withdraw(seen.id);
    expect(await alerts.watch().first, isEmpty);
  });

  test('partner offers are read in order of level', () async {
    db.write('offers', {
      'a': {'title': 'B', 'partner': 'P', 'level': 3},
      'b': {'title': 'A', 'partner': 'P', 'level': 1},
      'c': {'title': 'no level'},
    });
    expect([for (final o in await OffersRepository(db).watch().first) o.title], ['A', 'B']);
  });
}
