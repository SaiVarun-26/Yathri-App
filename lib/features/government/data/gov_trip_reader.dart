import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../../../core/utils/india_time.dart';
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

  /// Emits the trips that started from [from] onwards, up to [to] if given,
  /// and again each time a new one arrives.
  Stream<GovSnapshot> watch({required DateTime from, DateTime? to}) {
    var query = _db.ref('gov/trips').orderByChild('hour').startAt(IndiaTime.toEpoch(from));
    if (to != null) query = query.endBefore(IndiaTime.toEpoch(to));
    return query.limitToLast(limit).onValue.map((event) {
      final raw = event.snapshot.value;
      final trips = <AnonymousTripSummary>[];
      if (raw is Map) {
        for (final v in raw.values) {
          if (v is! Map) continue;
          try {
            trips.add(AnonymousTripSummaryDto.fromJson(v));
          } catch (_) {
            // Ignore malformed records.
          }
        }
      }
      return GovSnapshot(
        trips: trips,
        receivedAt: DateTime.now(),
        truncated: event.snapshot.children.length >= limit,
      );
    });
  }

  /// True while the portal is connected to the database.
  Stream<bool> connection() =>
      _db.ref('.info/connected').onValue.map((e) => e.snapshot.value == true);
}
