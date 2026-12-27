import 'package:flutter/foundation.dart';

import 'anonymous_trip_summary.dart';

/// One summary as it reached this dashboard, for checking that phones are
/// getting through. It holds nothing the summary itself does not, apart from
/// when it arrived.
@immutable
class IncomingTrip {
  const IncomingTrip({required this.id, required this.trip, this.receivedAt});

  /// The record's random id. It says nothing about the trip or the traveller.
  final String id;
  final AnonymousTripSummary trip;

  /// When this dashboard received it. Null for a trip that was already in the
  /// database: no arrival time is stored there, so nobody can look it up.
  final DateTime? receivedAt;
}

/// Notices which trip arrived last by comparing each update with the one
/// before. Kept in memory only, and only for the latest trip.
class ArrivalLog {
  Set<String>? _seen;
  IncomingTrip? _latest;

  /// Takes every trip now in the feed and returns the latest arrival.
  IncomingTrip? update(Map<String, AnonymousTripSummary> trips, DateTime at) {
    final seen = _seen;
    _seen = trips.keys.toSet();
    if (seen != null) {
      final arrived = _newest(trips.entries.where((e) => !seen.contains(e.key)));
      if (arrived != null) return _latest = IncomingTrip(id: arrived.key, trip: arrived.value, receivedAt: at);
    }
    if (trips.containsKey(_latest?.id)) return _latest;
    final newest = _newest(trips.entries);
    return _latest = newest == null ? null : IncomingTrip(id: newest.key, trip: newest.value);
  }

  static MapEntry<String, AnonymousTripSummary>? _newest(Iterable<MapEntry<String, AnonymousTripSummary>> trips) {
    MapEntry<String, AnonymousTripSummary>? newest;
    for (final e in trips) {
      if (newest == null || e.value.hourStart.isAfter(newest.value.hourStart)) newest = e;
    }
    return newest;
  }
}
