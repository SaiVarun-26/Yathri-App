import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../../../core/utils/india_time.dart';
import '../../../core/utils/throttle.dart';
import '../domain/anonymous_trip_summary.dart';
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

/// Admin-side read access to anonymous summaries. Security rules restrict
/// `gov/` reads to accounts with the `admin` custom claim.
class GovTripReader {
  GovTripReader(this._db, {this.limit = 20000});
  final FirebaseDatabase _db;
  final int limit;

  Query _between(DateTime from, DateTime? to) {
    var query = _db.ref('gov/trips').orderByChild('hour').startAt(IndiaTime.toEpoch(from));
    if (to != null) query = query.endBefore(IndiaTime.toEpoch(to));
    return query.limitToLast(limit);
  }

  /// Emits the trips that started from [from] onwards, up to [to] if given,
  /// and again as new ones arrive, at most every few seconds.
  Stream<GovSnapshot> watch({required DateTime from, DateTime? to}) {
    // Records never change once written, so each is read only once.
    var known = <Object?, AnonymousTripSummary>{};
    return _between(from, to).onValue.transform(atMostEvery(const Duration(seconds: 3))).map((event) {
      known = _parse(event.snapshot.value, known);
      return _snapshot(known);
    });
  }

  /// The same, once.
  Future<GovSnapshot> load({required DateTime from, DateTime? to}) async =>
      _snapshot(_parse((await _between(from, to).get()).value, const {}));

  GovSnapshot _snapshot(Map<Object?, AnonymousTripSummary> trips) => GovSnapshot(
        trips: trips.values.toList(),
        receivedAt: DateTime.now(),
        truncated: trips.length >= limit,
      );

  static Map<Object?, AnonymousTripSummary> _parse(Object? raw, Map<Object?, AnonymousTripSummary> known) {
    final out = <Object?, AnonymousTripSummary>{};
    if (raw is! Map) return out;
    for (final MapEntry(:key, :value) in raw.entries) {
      final seen = known[key];
      if (seen != null) {
        out[key] = seen;
      } else if (value is Map) {
        try {
          out[key] = AnonymousTripSummaryDto.fromJson(value);
        } catch (_) {
          // Ignore malformed records.
        }
      }
    }
    return out;
  }

  /// True while the portal is connected to the database.
  Stream<bool> connection() =>
      _db.ref('.info/connected').onValue.map((e) => e.snapshot.value == true);
}
