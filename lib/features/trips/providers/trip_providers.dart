import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../../settings/data/settings_repository.dart';
import '../../settings/providers/settings_providers.dart';
import '../../transparency/providers/transparency_providers.dart';
import '../data/trip_local_source.dart';
import 'mode_providers.dart';
import '../data/trip_remote_source.dart';
import '../data/trip_repository_impl.dart';
import '../domain/transport_mode.dart';
import '../domain/trip.dart';
import '../domain/trip_repository.dart';

final tripRemoteSourceProvider = Provider<TripRemoteSource?>((ref) {
  if (!ref.watch(firebaseAvailableProvider)) return null;
  return FirebaseTripRemoteSource(FirebaseDatabase.instance);
});

final tripRepositoryProvider = Provider<TripRepository>((ref) {
  return TripRepositoryImpl(
    local: FileTripLocalSource(),
    remote: ref.watch(tripRemoteSourceProvider),
    // Read lazily so the repository is not rebuilt when auth resolves.
    cloudUid: () => ref.read(authSessionProvider).value?.cloudUid,
  );
});

/// Single owner of the trip list. Every completed trip flows through here:
/// import → local save → UI refresh → sharing + transparency → cloud queue.
class TripsNotifier extends AsyncNotifier<List<Trip>> {
  StreamSubscription<bool>? _connectionSub;
  bool _syncing = false;

  /// Trips being uploaded, and trips the user has deleted. An upload can take
  /// half a minute, and a trip can be corrected, deleted or picked up again by
  /// another retry in the meantime.
  final _uploading = <String>{};
  final _deleted = <String>{};

  @override
  Future<List<Trip>> build() async {
    final repo = ref.watch(tripRepositoryProvider);
    ref.onDispose(() => _connectionSub?.cancel());
    // A new sign-in brings back that account's trips, and backs up these.
    ref.listen(authSessionProvider.select((s) => s.value?.cloudUid), (before, uid) {
      if (uid != null && uid != before) unawaited(_syncWhenOnline());
    });

    final local = await repo.loadAll();
    unawaited(_postLoad());
    return local;
  }

  Future<void> _postLoad() async {
    await importPending();
    await _syncWhenOnline();

    // Re-sync every time the backend connection comes back.
    final remote = ref.read(tripRemoteSourceProvider);
    _connectionSub = remote?.connection.listen((online) {
      if (online) unawaited(_syncWhenOnline());
    });
  }

  /// Resolves the session behind the backup, retrying sign-in if the first attempt
  /// happened offline.
  Future<AuthSession?> _ensureAuth({bool retry = false}) async {
    try {
      var session = await ref.read(authSessionProvider.future);
      if (!session.cloud && retry && ref.read(firebaseAvailableProvider)) {
        ref.invalidate(authSessionProvider);
        session = await ref.read(authSessionProvider.future);
      }
      return session;
    } catch (_) {
      return null;
    }
  }

  /// The stored choices. Waits for them: right after launch they may still be
  /// loading, and "not loaded" must not be mistaken for "not allowed".
  Future<AppSettings?> _settings() async {
    try {
      return await ref.read(settingsProvider.future);
    } catch (_) {
      return null;
    }
  }

  Future<void> _syncWhenOnline() async {
    if (_syncing) return;
    _syncing = true;
    try {
      await _ensureAuth(retry: true);
      final merged = await ref.read(tripRepositoryProvider).sync();
      if (merged != null) state = AsyncData(_merge(merged, onlyIfNewer: true));
      await retryPendingShares();
    } catch (e) {
      debugPrint('Sync failed, will retry on reconnect: $e');
    } finally {
      _syncing = false;
    }
  }

  /// Imports trips detected by the background service, saves them, refreshes
  /// every dependent provider, then processes sharing. Never throws.
  Future<void> importPending() async {
    try {
      final repo = ref.read(tripRepositoryProvider);
      final detected = await repo.importPending();
      if (detected.isEmpty) return;

      // The detector's first guess is refined with what the user has told us
      // (their vehicles and past corrections). Already on disk either way, so
      // publish to the UI immediately.
      final added = await ref.read(modeRefinerProvider).refine(detected);
      state = AsyncData(_merge(added));
      await _shareAndQueue(added, logKept: true);
    } catch (e) {
      debugPrint('Importing detected trips failed: $e');
    }
  }

  /// Shares trips whose upload previously failed (offline, signed-out), but
  /// only those that started after consent was given.
  Future<void> retryPendingShares() async {
    final settings = await _settings();
    if (settings == null || !settings.shareAnonymously) return;
    if (!((await _ensureAuth())?.cloud ?? false)) return;
    final since = settings.consentSinceMs ?? 0;
    final candidates = (state.value ?? const <Trip>[])
        .where((t) => !t.sharedWithGovernment && t.startTime.millisecondsSinceEpoch >= since)
        .toList();
    if (candidates.isEmpty) return;
    await _shareAndQueue(candidates, logKept: false);
  }

  Future<void> _shareAndQueue(List<Trip> trips, {required bool logKept}) async {
    final settings = await _settings();
    final session = await _ensureAuth();
    final sharing = ref.read(governmentSharingServiceProvider);

    for (final waiting in trips) {
      final trip = _current(waiting.id);
      if (trip == null || (trip.sharedWithGovernment && !logKept)) continue;
      if (!_uploading.add(trip.id)) continue;
      var shared = trip.sharedWithGovernment;
      try {
        // Only trips that began after consent are eligible; needs a signed-in cloud session.
        final eligible = (settings?.shareAnonymously ?? false) &&
            (session?.cloud ?? false) &&
            trip.startTime.millisecondsSinceEpoch >= (settings?.consentSinceMs ?? 0);
        final outcome = await sharing.process(trip, consented: eligible, logKept: logKept);
        ref.read(transparencyProvider.notifier).replace(outcome.logs);
        shared = outcome.trip.sharedWithGovernment;
      } catch (e) {
        debugPrint('Sharing step failed for ${trip.id}: $e');
      } finally {
        _uploading.remove(trip.id);
      }
      // Start from the trip as it is now, not as it was before the upload.
      final latest = _current(trip.id);
      if (latest == null) continue;
      // Nothing new to save, such as for a trip outside every region.
      if (!logKept && shared == latest.sharedWithGovernment) continue;
      await _put(shared == latest.sharedWithGovernment ? latest : latest.copyWith(sharedWithGovernment: shared));
    }
  }

  Trip? _current(String id) {
    if (_deleted.contains(id)) return null;
    for (final t in state.value ?? const <Trip>[]) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Shows [trip], then saves it and queues the private cloud copy
  /// (offline-safe). In that order, so nothing ever builds on an older version.
  Future<void> _put(Trip trip) async {
    state = AsyncData(_merge([trip]));
    await ref.read(tripRepositoryProvider).save(trip);
  }

  /// User correction of the detected mode. Recomputes cost.
  Future<void> correctMode(Trip trip, TransportMode mode) async {
    // Keep the movement signature of this journey with the right answer, so
    // similar journeys are recognised better next time.
    await ref.read(modeRefinerProvider).recordCorrection(trip, mode);
    final latest = _current(trip.id);
    if (latest == null) return;
    await _put(latest.copyWith(
      mode: mode,
      modeConfidence: 1,
      costInr: mode.estimateCost(trip.distanceKm),
      userCorrectedMode: true,
    ));
  }

  Future<void> delete(Trip trip) async {
    forget([trip.id]);
    await ref.read(tripRepositoryProvider).delete(trip.id);
  }

  /// Takes trips off the screen for good. An upload that is still running
  /// cannot bring them back.
  void forget(Iterable<String> ids) {
    _deleted.addAll(ids);
    state = AsyncData(_merge(const []));
  }

  /// The trips on screen with [changes] added, newest first. What is on screen
  /// may be ahead of storage, so a sync only brings in versions that are newer.
  List<Trip> _merge(Iterable<Trip> changes, {bool onlyIfNewer = false}) {
    final byId = {for (final t in state.value ?? const <Trip>[]) t.id: t};
    for (final t in changes) {
      final mine = byId[t.id];
      if (onlyIfNewer && mine != null && !t.updatedAt.isAfter(mine.updatedAt)) continue;
      byId[t.id] = t;
    }
    _deleted.forEach(byId.remove);
    return byId.values.toList()..sort((a, b) => b.startTime.compareTo(a.startTime));
  }
}

final tripsProvider = AsyncNotifierProvider<TripsNotifier, List<Trip>>(TripsNotifier.new);

/// Convenience: trips list or empty while loading.
final tripListProvider = Provider<List<Trip>>((ref) => ref.watch(tripsProvider).value ?? const []);

final tripByIdProvider = Provider.family<Trip?, String>((ref, id) {
  for (final t in ref.watch(tripListProvider)) {
    if (t.id == id) return t;
  }
  return null;
});
