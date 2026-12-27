import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/government/data/gov_trip_uploader.dart';
import 'package:yathri/features/government/domain/anonymous_trip_summary.dart';
import 'package:yathri/features/government/domain/region_config.dart';
import 'package:yathri/features/government/services/background_sharing.dart';
import 'package:yathri/features/trips/data/trip_dto.dart';
import 'package:yathri/features/trips/data/trip_local_source.dart';
import 'package:yathri/features/trips/data/trip_repository_impl.dart';

import '../fixtures.dart';

class _Uploader implements GovTripUploader {
  _Uploader({this.offline = false, this.meanwhile});
  final bool offline;
  final Future<void> Function()? meanwhile;
  final sent = <AnonymousTripSummary>[];

  @override
  Future<void> upload(RegionConfig region, AnonymousTripSummary summary) async {
    if (offline) throw TimeoutException('offline');
    sent.add(summary);
    await meanwhile?.call();
  }
}

/// How trips pass between the background service and the app, on disk.
void main() {
  late Directory dir;
  final finished = TripDto.fromDomain(trip());

  setUp(() async {
    useRegionFiles();
    dir = await Directory.systemTemp.createTemp('flowatlas_test');
    tripsDirectory = () async => dir;
    SharedPreferences.setMockInitialValues({'share_anonymously': true, 'consent_since_ms': 0});
  });
  tearDown(() => dir.delete(recursive: true));

  /// A trip that finished two minutes ago and that the app has not collected.
  Future<void> leaveWaiting([TripDto? other]) async {
    final waiting = other ?? finished;
    await PendingTripInbox.put(waiting);
    final file = File('${dir.path}/pending_trips/${waiting.id}.json');
    await file.setLastModified(DateTime.now().subtract(const Duration(minutes: 2)));
  }

  group('the inbox', () {
    test('hands a trip out again until it has been saved', () async {
      await PendingTripInbox.put(finished);
      expect(await PendingTripInbox.take(), hasLength(1));
      expect(await PendingTripInbox.take(), hasLength(1), reason: 'the app crashed before saving it');
      await PendingTripInbox.done([finished.id]);
      expect(await PendingTripInbox.take(), isEmpty);
    });

    test('never gives a trip to the app and the service at once', () async {
      await PendingTripInbox.put(finished);
      expect(await PendingTripInbox.claim(finished.id), isTrue);
      expect(await PendingTripInbox.take(), isEmpty, reason: 'the service is sharing it');

      await PendingTripInbox.release(TripDto.fromDomain(trip(shared: true)));
      expect((await PendingTripInbox.take()).single.shared, isTrue);
      expect(await PendingTripInbox.claim(finished.id), isFalse, reason: 'the app has it');
    });

    test('recovers a trip from a service that was stopped during an upload', () async {
      await PendingTripInbox.put(finished);
      await PendingTripInbox.claim(finished.id);
      await PendingTripInbox.restoreAbandoned();
      expect(await PendingTripInbox.take(), hasLength(1));
    });
  });

  group('sharing while the app is closed', () {
    test('sends a waiting trip once and hands it over as shared', () async {
      await leaveWaiting();
      final up = _Uploader();
      final sharing = BackgroundSharing(connect: () async => up);
      expect(await sharing.run(), isTrue);
      expect(await sharing.run(), isTrue);
      expect(up.sent, hasLength(1));
      expect((await PendingTripInbox.take()).single.shared, isTrue);
    });

    test('keeps the trip and asks to try again when offline', () async {
      await leaveWaiting();
      final sharing = BackgroundSharing(connect: () async => _Uploader(offline: true));
      expect(await sharing.run(), isFalse);
      expect((await PendingTripInbox.take()).single.shared, isFalse);
    });

    test('sends nothing without consent, or from before it was given', () async {
      final up = _Uploader();
      final sharing = BackgroundSharing(connect: () async => up);
      await leaveWaiting();
      SharedPreferences.setMockInitialValues({'share_anonymously': false});
      await sharing.run();
      SharedPreferences.setMockInitialValues({
        'share_anonymously': true,
        'consent_since_ms': finished.startMs + 1,
      });
      await sharing.run();
      expect(up.sent, isEmpty);
    });

    test('keeps a trip outside every region on the phone', () async {
      await leaveWaiting(TripDto.fromDomain(trip(from: bengaluru, to: bengaluru)));
      final up = _Uploader();
      expect(await BackgroundSharing(connect: () async => up).run(), isTrue, reason: 'nothing to try again');
      expect(up.sent, isEmpty);
      expect((await PendingTripInbox.take()).single.shared, isFalse);
    });

    test('does not bring a trip back that was erased during the upload', () async {
      await leaveWaiting();
      final up = _Uploader(meanwhile: PendingTripInbox.clear);
      await BackgroundSharing(connect: () async => up).run();
      expect(await PendingTripInbox.take(), isEmpty);
    });
  });

  test('the diary keeps each trip once and reads it back whole', () async {
    final repo = TripRepositoryImpl(local: FileTripLocalSource());
    await PendingTripInbox.put(finished);
    expect(await repo.importPending(), hasLength(1));
    expect(await repo.importPending(), isEmpty);
    final again = await TripRepositoryImpl(local: FileTripLocalSource()).loadAll();
    expect(TripDto.fromDomain(again.single).toLocalJson(), finished.toLocalJson());
  });

  test('erasing leaves nothing behind, damaged copies included', () async {
    await File('${dir.path}/yathri_trips.json').writeAsString('{"cut off');
    final local = FileTripLocalSource();
    expect(await local.readAll(), isEmpty);
    await PendingTripInbox.put(finished);
    await ActiveTripLog.add(trip().route);
    final names = [await for (final f in dir.list()) f.path];
    expect(names.where((n) => n.contains('.damaged-')), hasLength(1), reason: 'set aside, not lost');

    await TripRepositoryImpl(local: local).deleteAll();
    final left = [await for (final f in dir.list(recursive: true)) if (f is File) f];
    expect(await left.single.readAsString(), '[]');
  });

  test('the trip being recorded survives a line that was cut off', () async {
    final route = trip().route;
    await ActiveTripLog.add([route.first]);
    await File('${dir.path}/active_trip.jsonl').writeAsString('\n{"lat":13.0', mode: FileMode.append);
    await ActiveTripLog.add([route.last]);
    expect([for (final p in await ActiveTripLog.read()) p.toJson()], [route.first.toJson(), route.last.toJson()]);
    await ActiveTripLog.clear();
    expect(await ActiveTripLog.read(), isEmpty);
  });
}
