import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../../../core/utils/throttle.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/region.dart';
import 'anonymous_trip_summary_dto.dart';

/// The anonymous summaries for one span of dates, as last received.
@immutable
class GovSnapshot {
  const GovSnapshot({required this.trips, required this.receivedAt, this.truncated = false});

  final List<AnonymousTripSummary> trips;
  final DateTime receivedAt;

  /// True when there were more trips than the portal loads at once, so older
  /// ones in the span are missing. Shown to the user, never hidden.
  final bool truncated;
}

/// Portal-side read access to one client's anonymous summaries, at
/// `regions/{client}/trips`. The database rules only let that client's own
/// accounts read there.
class GovTripReader {
  GovTripReader(this._db, this._region, {this.limit = 20000});
  final FirebaseDatabase _db;
  final Region _region;
  final int limit;

  Query _between(DateTime from, DateTime? to) {
    final clock = _region.config.clock;
    var query = _db.ref('${_region.config.dataPath}/trips').orderByChild('hour').startAt(clock.toEpoch(from));
    if (to != null) query = query.endBefore(clock.toEpoch(to));
    return query.limitToLast(limit);
  }

  /// Emits the trips that started from [from] onwards, up to [to] if given,
  /// and again as new ones arrive, at most every few seconds.
  Stream<GovSnapshot> watch({required DateTime from, DateTime? to}) {
    // Records never change once written, so each is read only once.
    var known = <Object?, AnonymousTripSummary?>{};
    return _between(from, to).onValue.transform(atMostEvery(const Duration(seconds: 3))).map((event) {
      known = _parse(event.snapshot.value, known);
      return _snapshot(known);
    });
  }

  /// The same, once.
  Future<GovSnapshot> load({required DateTime from, DateTime? to}) async =>
      _snapshot(_parse((await _between(from, to).get()).value, const {}));

  GovSnapshot _snapshot(Map<Object?, AnonymousTripSummary?> records) => GovSnapshot(
        trips: records.values.nonNulls.toList(),
        receivedAt: DateTime.now(),
        truncated: records.length >= limit,
      );

  /// Null marks a record that is not shown: one that cannot be read, or that
  /// neither starts nor ends in this region and so does not belong here.
  Map<Object?, AnonymousTripSummary?> _parse(Object? raw, Map<Object?, AnonymousTripSummary?> known) => {
        if (raw is Map)
          for (final MapEntry(:key, :value) in raw.entries) key: known.containsKey(key) ? known[key] : _read(value),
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

  /// True while the portal is connected to the database.
  Stream<bool> connection() => _db.ref('.info/connected').onValue.map((e) => e.snapshot.value == true);
}
