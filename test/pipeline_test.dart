import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/alerts/data/firebase_alerts_repository.dart';
import 'package:yathri/features/alerts/domain/local_alert.dart';
import 'package:yathri/features/government/data/gov_trip_reader.dart';
import 'package:yathri/features/government/data/gov_trip_uploader.dart';
import 'package:yathri/features/government/domain/area_traffic.dart';
import 'package:yathri/features/government/domain/daily_overview.dart';
import 'package:yathri/features/government/domain/region.dart';
import 'package:yathri/features/government/regions/sri_lanka.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/government/services/government_sharing_service.dart';
import 'package:yathri/features/rewards/data/offers_repository.dart';
import 'package:yathri/features/transparency/data/transparency_repository.dart';
import 'package:yathri/features/transparency/domain/transparency_log.dart';
import 'package:yathri/features/trips/data/trip_dto.dart';
import 'package:yathri/features/trips/data/trip_local_source.dart';
import 'package:yathri/features/trips/data/trip_remote_source.dart';
import 'package:yathri/features/trips/data/trip_repository_impl.dart';
import 'package:yathri/features/trips/domain/track_point.dart';
import 'package:yathri/features/trips/services/trip_detection_engine.dart';

import 'fake_database.dart';
import 'fixtures.dart';

/// Runs the app's real repositories against an in-memory database, from a
/// finished trip on a phone to the figures on the Government dashboard.
void main() {
  late FakeDatabase db;
  late Region region;
  setUpAll(() async => region = await loadRegion(tamilNadu));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = FakeDatabase();
  });

  GovernmentSharingService phone() => GovernmentSharingService(
        transparency: TransparencyRepository(),
        uploader: FirebaseGovTripUploader(db),
      );

  test('raw GPS fixes become a diary entry, a dashboard figure and a heatmap', () async {
    final dir = await Directory.systemTemp.createTemp('flowatlas_test');
    tripsDirectory = () async => dir;
    addTearDown(() => dir.delete(recursive: true));
    final diary = TripRepositoryImpl(local: FileTripLocalSource());
    final sharing = phone();
    var logs = const <TransparencyLog>[];

    // Six rides, each 6 km north from Guindy in ten minutes, from 9:00 on.
    for (var ride = 0; ride < 6; ride++) {
      final saved = <Future<void>>[];
      final detector = TripDetectionEngine(
        onTripCompleted: (t) => saved.add(PendingTripInbox.put(TripDto.fromDomain(t))),
      );
      final start = DateTime.utc(2026, 12, 27, 3, 30 + ride);
      for (var s = 0; s <= 600; s += 3) {
        detector.ingest(TrackPoint(
          lat: 13.0080 + s * 10 / 111195,
          lng: 80.2130,
          time: start.add(Duration(seconds: s)),
          speed: s == 0 ? 0 : 10,
          accuracy: 8,
        ));
      }
      detector.tick(start.add(const Duration(minutes: 14)));
      await Future.wait(saved);

      final found = (await diary.importPending()).single;
      final result = await sharing.process(found, consented: true);
      await diary.save(result.trip);
      logs = result.logs;
    }

    final entry = (await diary.loadAll()).first;
    expect(entry.distanceKm, closeTo(6, 0.05));
    expect(entry.route, isNotEmpty, reason: 'the route stays on the phone');
    expect(entry.sharedWithGovernment, isTrue);

    final snapshot = await GovTripReader(db, region).load(from: DateTime(2026, 12, 27));
    final now = DateTime(2026, 12, 27, 10);
    final overview = DailyOverview.build(snapshot.trips, CongestionModel.learn(snapshot.trips), now, region);
    expect(overview.today.trips, 6);
    expect(overview.today.avgKm, 6);
    expect(overview.today.avgMinutes, 10);
    expect(overview.hourlyToday[9], 6);
    final heat = AreaTrafficBuilder.heat(snapshot.trips, region, region.byId('chennai')!);
    expect({for (final c in heat) c.zone.id: c.weight}, {'1300_8021': 6, '1306_8021': 6});

    // The Privacy page describes the very record the server holds.
    final uploads = [for (final l in logs) if (l.kind == TransparencyKind.sharedAnonymous) l];
    expect(uploads, hasLength(6));
    final record = db.writes.last.$2! as Map;
    expect(uploads.first.detail, startsWith('Area ${record['originZone']} to area ${record['destinationZone']}, '));
    expect(uploads.first.detail, contains('${(record['distanceKm']! as num).toStringAsFixed(1)} km in about ${record['durationMin']} min'));
    expect(uploads.first.detail, contains('27 Dec around 9 AM'));
    expect(uploads.first.fields, hasLength(record.length));
  });

  test('a trip travels from the phone to the dashboard', () async {
    final service = phone();
    for (var i = 0; i < 6; i++) {
      await service.process(trip(), consented: true);
    }

    final snapshot = await GovTripReader(db, region).load(from: DateTime(2026, 12, 27));
    expect(snapshot.trips, hasLength(6));

    final now = DateTime(2026, 12, 27, 10);
    final model = CongestionModel.learn(snapshot.trips);
    final overview = DailyOverview.build(snapshot.trips, model, now, region);
    expect(overview.today.trips, 6);
    expect(overview.today.avgKm, 8.5);
    expect(overview.peakHour, 9);
    final busiest = AreaTrafficBuilder.build(snapshot.trips, model, region).first;
    expect(busiest.area, region.byId('chennai'));
    expect(busiest.trips, 6);
  });

  test('only the agreed fields ever reach the server', () async {
    await phone().process(trip(), consented: true);
    final (path, record) = db.writes.first;
    expect(path, matches(RegExp(r'^regions/india_tamil-nadu/trips/[0-9a-f]{8}-[0-9a-f-]{27}$')));
    expect(record, {
      'originZone': '1300_8021',
      'destinationZone': '1297_8022',
      'mode': 'bus',
      'distanceKm': 8.5,
      'hour': DateTime.utc(2026, 12, 27, 3, 30).millisecondsSinceEpoch,
      'durationMin': 20,
    });
    expect(db.writes, hasLength(1));
  });

  test('each government receives only trips in its own region', () async {
    final lanka = await loadRegion(sriLanka);
    for (var i = 0; i < 3; i++) {
      await phone().process(trip(), consented: true);
    }
    await phone().process(trip(from: colombo, to: kandy), consented: true);
    await phone().process(trip(from: bengaluru, to: bengaluru), consented: true);
    expect(db.writes, hasLength(4), reason: 'the Bengaluru trip stays on the phone');

    final day = DateTime(2026, 12, 27);
    expect((await GovTripReader(db, region).load(from: day)).trips, hasLength(3));
    expect([for (final t in (await GovTripReader(db, lanka).load(from: day)).trips) t.originZone], [colombo]);
  });

  test('a dashboard ignores records that do not belong to its region', () async {
    final lanka = await loadRegion(sriLanka);
    // Written straight to the wrong place, as only a faulty app would.
    await FirebaseGovTripUploader(db).upload(sriLanka, summary(at: DateTime(2026, 12, 27, 9)));
    await FirebaseGovTripUploader(db)
        .upload(sriLanka, summary(from: colombo, to: kandy, at: DateTime(2026, 12, 27, 9)));
    final shown = (await GovTripReader(db, lanka).load(from: DateTime(2026, 12, 27))).trips;
    expect([for (final t in shown) t.originZone], [colombo]);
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
    final sub = GovTripReader(db, region)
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
    db.write('${tamilNadu.dataPath}/trips/broken', {'hour': DateTime.utc(2026, 12, 27, 5).millisecondsSinceEpoch, 'originZone': 7});
    final snapshot = await GovTripReader(db, region).load(from: DateTime(2026, 12, 27));
    expect(snapshot.trips, hasLength(1));
  });

  test('says when there are more trips than it loads', () async {
    for (var i = 0; i < 3; i++) {
      await phone().process(trip(), consented: true);
    }
    final snapshot = await GovTripReader(db, region, limit: 2).load(from: DateTime(2026, 12, 27));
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
    final alerts = FirebaseAlertsRepository(db, tamilNadu);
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
    expect(await FirebaseAlertsRepository(db, sriLanka).watch().first, isEmpty, reason: 'another government');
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
