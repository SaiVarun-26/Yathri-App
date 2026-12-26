import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../transparency/data/transparency_repository.dart';
import '../../transparency/domain/transparency_log.dart';
import '../../trips/domain/trip.dart';
import '../data/gov_trip_uploader.dart';
import '../domain/anonymous_trip_summary.dart';
import 'active_day_counter.dart';

/// Decides what leaves the device for each finished trip, uploads only the
/// anonymous summary (when the user has consented), and records every
/// decision in the transparency log.
///
/// Trips that finish while the app is closed are uploaded by
/// `BackgroundSharing` instead and arrive here already marked as shared.
class GovernmentSharingService {
  GovernmentSharingService({
    required this._transparency,
    this._uploader,
    this._counter,
  });

  final TransparencyRepository _transparency;
  final GovTripUploader? _uploader;
  final ActiveDayCounter? _counter;
  static const _uuid = Uuid();

  /// Processes a new trip. Returns the trip with its shared flag updated, plus
  /// the refreshed transparency log list.
  Future<({Trip trip, List<TransparencyLog> logs})> process(
    Trip trip, {
    required bool consented,
    bool logKept = true,
  }) async {
    var updated = trip;
    var logs = await _transparency.load();
    final when = DateFormat('d MMM, h:mm a').format(trip.startTime);

    if (logKept) {
      logs = await _transparency.add(TransparencyLog(
        id: _uuid.v4(),
        time: DateTime.now(),
        kind: TransparencyKind.keptOnDevice,
        title: 'Trip kept on your phone',
        detail: 'Your exact route and places for the $when trip never left this device.',
        tripId: trip.id,
        fields: const ['Exact GPS route', 'Exact start and end points'],
      ));
    }

    // Sent by the background service; only the log entry is missing.
    if (logKept && trip.sharedWithGovernment) {
      logs = await _transparency.add(_sharedLog(trip));
      return (trip: updated, logs: await _logDailyCounts(logs));
    }

    final uploader = _uploader;
    if (consented && uploader != null && !trip.sharedWithGovernment) {
      try {
        final summary = AnonymousTripSummary.fromTrip(trip);
        await uploader.upload(summary);
        updated = trip.copyWith(sharedWithGovernment: true);
        logs = await _transparency.add(_sharedLog(trip));
        await _counter?.record(summary.hourStart);
        logs = await _logDailyCounts(logs);
      } catch (_) {
        // Leave unshared; it is retried the next time sharing is processed.
      }
    }
    return (trip: updated, logs: logs);
  }

  /// One entry for each day this phone was added to the daily total, whether
  /// the app or the background service did it.
  Future<List<TransparencyLog>> _logDailyCounts(List<TransparencyLog> logs) async {
    var out = logs;
    for (final day in await ActiveDayCounter.takeUnlogged()) {
      out = await _transparency.add(TransparencyLog(
        id: _uuid.v4(),
        time: DateTime.now(),
        kind: TransparencyKind.sharedAnonymous,
        title: 'Counted once for ${DateFormat('d MMM').format(day)}',
        detail: 'The Government sees how many phones shared trips each day. Yours added 1 to that total. '
            'No ID was sent, so it cannot be linked to you or to your trips.',
        fields: const ['Daily total, plus 1'],
      ));
    }
    return out;
  }

  /// Exactly what was sent, in words.
  TransparencyLog _sharedLog(Trip trip) {
    final s = AnonymousTripSummary.fromTrip(trip);
    return TransparencyLog(
      id: _uuid.v4(),
      time: DateTime.now(),
      kind: TransparencyKind.sharedAnonymous,
      title: 'Anonymous summary shared',
      detail: 'Area ${s.originZone} to area ${s.destinationZone}, ${s.mode.label}, '
          '${s.distanceKm.toStringAsFixed(1)} km in about ${s.durationMinutes} min, '
          '${DateFormat('d MMM').format(s.hourStart)} around ${DateFormat('h a').format(s.hourStart)}. '
          'Why: you allowed anonymous sharing, and this helps plan buses, roads and parking.',
      tripId: trip.id,
      fields: const [
        'Origin zone',
        'Destination zone',
        'Mode',
        'Distance',
        'Duration',
        'Date and hour',
      ],
    );
  }
}
