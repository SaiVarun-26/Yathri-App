import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/auth/providers/auth_providers.dart';
import 'package:yathri/features/government/data/gov_trip_uploader.dart';
import 'package:yathri/features/government/domain/anonymous_trip_summary.dart';
import 'package:yathri/features/government/domain/region_config.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/government/services/government_sharing_service.dart';
import 'package:yathri/features/transparency/data/transparency_repository.dart';
import 'package:yathri/features/transparency/providers/transparency_providers.dart';
import 'package:yathri/features/trips/data/trip_dto.dart';
import 'package:yathri/features/trips/data/trip_remote_source.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';
import 'package:yathri/features/trips/domain/trip.dart';
import 'package:yathri/features/trips/domain/trip_repository.dart';
import 'package:yathri/features/trips/providers/trip_providers.dart';

import '../fixtures.dart';

class _Repo implements TripRepository {
  final stored = <String, Trip>{};
  final pending = <Trip>[];

  @override
  Future<List<Trip>> loadAll() async => stored.values.toList();

  @override
  Future<List<Trip>> importPending() async {
    final added = [...pending];
    pending.clear();
    for (final t in added) {
      stored[t.id] = t;
    }
    return added;
  }

  @override
  Future<void> save(Trip trip) async => stored[trip.id] = trip;
  @override
  Future<void> delete(String id) async => stored.remove(id);
  @override
  Future<void> deleteAll() async => stored.clear();
  @override
  Future<List<Trip>?> sync() async => stored.values.toList();
}

/// A connection that takes as long as the test wants.
class _SlowUploader implements GovTripUploader {
  final sent = <AnonymousTripSummary>[];
  var gate = Completer<void>();

  @override
  Future<void> upload(RegionConfig region, AnonymousTripSummary summary) async {
    sent.add(summary);
    await gate.future;
  }
}

class _Remote implements TripRemoteSource {
  final online = StreamController<bool>.broadcast();

  @override
  Stream<bool> get connection => online.stream;
  @override
  Future<Map<String, TripDto>> fetchAll(String uid) async => const {};
  @override
  Future<void> upsert(String uid, TripDto trip) async {}
  @override
  Future<void> delete(String uid, String tripId) async {}
  @override
  Future<void> deleteAll(String uid) async {}
}

void main() {
  late _Repo repo;
  late _SlowUploader uploader;
  late _Remote remote;
  late ProviderContainer app;

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

  /// The app is open and idle, sharing is on, and a trip has just finished
  /// whose upload is still under way.
  setUp(() async {
    await loadRegion(tamilNadu);
    SharedPreferences.setMockInitialValues({'share_anonymously': true, 'consent_since_ms': 0});
    repo = _Repo();
    uploader = _SlowUploader();
    remote = _Remote();
    app = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      tripRemoteSourceProvider.overrideWithValue(remote),
      authSessionProvider.overrideWith((ref) async => const AuthSession(uid: 'me', cloud: true)),
      governmentSharingServiceProvider.overrideWithValue(
        GovernmentSharingService(transparency: TransparencyRepository(), uploader: uploader),
      ),
    ]);
    app.listen(tripsProvider, (_, _) {});
    await app.read(tripsProvider.future);
    await settle();
    repo.pending.add(trip());
    unawaited(app.read(tripsProvider.notifier).importPending());
    await settle();
    expect(uploader.sent, hasLength(1), reason: 'the upload has started');
  });
  tearDown(() => app.dispose());

  Trip onScreen() => app.read(tripListProvider).single;

  test('a finished trip is shared, saved and marked', () async {
    uploader.gate.complete();
    await settle();
    expect(onScreen().sharedWithGovernment, isTrue);
    expect(repo.stored.values.single.sharedWithGovernment, isTrue);
  });

  test('a returning connection does not send a trip that is already being sent', () async {
    remote.online.add(true);
    await settle();
    uploader.gate.complete();
    await settle();
    remote.online.add(true);
    await settle();
    expect(uploader.sent, hasLength(1));
  });

  test('a correction made during the upload is kept', () async {
    await app.read(tripsProvider.notifier).correctMode(onScreen(), TransportMode.car);
    uploader.gate.complete();
    await settle();
    for (final t in [onScreen(), repo.stored.values.single]) {
      expect(t.mode, TransportMode.car);
      expect(t.userCorrectedMode, isTrue);
      expect(t.sharedWithGovernment, isTrue);
    }
  });

  test('a trip deleted during the upload stays deleted', () async {
    await app.read(tripsProvider.notifier).delete(onScreen());
    uploader.gate.complete();
    await settle();
    expect(app.read(tripListProvider), isEmpty);
    expect(repo.stored, isEmpty);
  });
}
