import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../../../core/utils/throttle.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/incoming_trip.dart';
import '../domain/region.dart';
import 'anonymous_trip_summary_dto.dart';

/// The anonymous summaries for one span of dates, as last received.
@immutable
class GovSnapshot {
  const GovSnapshot({required this.trips, required this.receivedAt, this.truncated = false, this.latest});

  final List<AnonymousTripSummary> trips;
  final DateTime receivedAt;

  /// The last trip to arrive. Only for a live feed that keeps an [ArrivalLog].
  final IncomingTrip? latest;

  /// True when there were more trips than the portal loads at once, so older
  /// ones in the span are missing. Shown to the user, never hidden.
  final bool truncated;
}

/// Whether the database can be reached, by its own account.
enum DatabaseLink { connecting, online, offline }

/// Portal-side read access to one client's anonymous summaries, at
/// `regions/{client}/trips`. The database rules only let that client's own
/// accounts read there.
class GovTripReader {
  GovTripReader(this._db, this._region, {this.limit = 20000});
  final FirebaseDatabase _db;
  final Region _region;
  final int limit;

  Query get _byHour => _db.ref('${_region.config.dataPath}/trips').orderByChild('hour');

  Query _between(DateTime from, DateTime? to) {
    final clock = _region.config.clock;
    var query = _byHour.startAt(clock.toEpoch(from));
    if (to != null) query = query.endBefore(clock.toEpoch(to));
    return query.limitToLast(limit);
  }

  /// Emits the trips that started from [from] onwards, up to [to] if given,
  /// and again as new ones arrive, at most every few seconds. With [arrivals]
  /// each says which trip came last.
  Stream<GovSnapshot> watch({required DateTime from, DateTime? to, ArrivalLog? arrivals}) {
    // Records never change once written, so each is read only once.
    var known = <String, AnonymousTripSummary?>{};
    return _between(from, to).onValue.transform(atMostEvery(const Duration(seconds: 3))).map((event) {
      known = _parse(event.snapshot.value, known);
      return _snapshot(known, arrivals);
    });
  }

  /// The same, once.
  Future<GovSnapshot> load({required DateTime from, DateTime? to}) async =>
      _snapshot(_parse((await _between(from, to).get()).value, const {}));

  /// True once any trip at all has been received, however long ago.
  Future<bool> hasAny() async => (await _byHour.limitToLast(1).onValue.first).snapshot.value != null;

  GovSnapshot _snapshot(Map<String, AnonymousTripSummary?> records, [ArrivalLog? arrivals]) {
    final now = DateTime.now();
    final shown = {
      for (final MapEntry(:key, :value) in records.entries) key: ?value,
    };
    return GovSnapshot(
      trips: shown.values.toList(),
      receivedAt: now,
      truncated: records.length >= limit,
      latest: arrivals?.update(shown, now),
    );
  }

  /// Null marks a record that is not shown: one that cannot be read, or that
  /// neither starts nor ends in this region and so does not belong here.
  Map<String, AnonymousTripSummary?> _parse(Object? raw, Map<String, AnonymousTripSummary?> known) => {
        if (raw is Map)
          for (final MapEntry(:key, :value) in raw.entries)
            '$key': known.containsKey(key) ? known[key] : _read(value),
      };

  AnonymousTripSummary? _read(Object? value) {
    if (value is! Map) return null;
    try {
      final trip = AnonymousTripSummaryDto.fromJson(value, _region.config.clock);
      return _region.contains(trip.originZone) || _region.contains(trip.destinationZone) ? trip : null;
    } catch (_) {
      return null;
    }
  }

  /// The database's own connection state. A new connection takes a moment, so
  /// it only counts as offline once [patience] has run out.
  Stream<DatabaseLink> link({Duration patience = const Duration(seconds: 8)}) {
    late final StreamController<DatabaseLink> out;
    StreamSubscription<DatabaseEvent>? input;
    Timer? waiting;
    out = StreamController(
      onListen: () {
        out.add(DatabaseLink.connecting);
        waiting = Timer(patience, () {
          waiting = null;
          out.add(DatabaseLink.offline);
        });
        input = _db.ref('.info/connected').onValue.listen((event) {
          if (event.snapshot.value == true) {
            waiting?.cancel();
            waiting = null;
            out.add(DatabaseLink.online);
          } else if (waiting == null) {
            out.add(DatabaseLink.offline);
          }
        }, onError: out.addError);
      },
      onPause: () => input?.pause(),
      onResume: () => input?.resume(),
      onCancel: () {
        waiting?.cancel();
        return input?.cancel();
      },
    );
    return out.stream;
  }
}
