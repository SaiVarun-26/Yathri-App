import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../transparency/data/transparency_repository.dart';
import '../../transparency/domain/transparency_log.dart';
import '../../trips/domain/trip.dart';
import '../data/gov_trip_uploader.dart';
import '../data/region_loader.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/region_config.dart';

/// Decides what leaves the device for each finished trip, uploads only the
/// anonymous summary (when the user has consented), and records every
/// decision in the transparency log.
///
/// A summary goes to one government only, the one whose region the trip was
/// in. Trips outside every region are never sent.
///
/// Trips that finish while the app is closed are uploaded by
/// `BackgroundSharing` instead and arrive here already marked as shared.
class GovernmentSharingService {
  GovernmentSharingService({
    required this._transparency,
    this._uploader,
  });

  final TransparencyRepository _transparency;
  final GovTripUploader? _uploader;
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
      final region = await RegionLoader.ofTrip(trip.originZone, trip.destinationZone);
      if (region != null) logs = await _transparency.add(_sharedLog(trip, region));
      return (trip: updated, logs: logs);
    }

    final uploader = _uploader;
    if (consented && uploader != null && !trip.sharedWithGovernment) {
      try {
        final region = await RegionLoader.ofTrip(trip.originZone, trip.destinationZone);
        if (region == null) return (trip: updated, logs: logs);
        await uploader.upload(region, AnonymousTripSummary.fromTrip(trip, region.clock));
        updated = trip.copyWith(sharedWithGovernment: true);
        logs = await _transparency.add(_sharedLog(trip, region));
      } catch (_) {
        // Leave unshared; it is retried the next time sharing is processed.
      }
    }
    return (trip: updated, logs: logs);
  }

  /// Exactly what was sent, and to whom, in words.
  TransparencyLog _sharedLog(Trip trip, RegionConfig region) {
    final s = AnonymousTripSummary.fromTrip(trip, region.clock);
    return TransparencyLog(
      id: _uuid.v4(),
      time: DateTime.now(),
      kind: TransparencyKind.sharedAnonymous,
      title: 'Anonymous summary shared',
      detail: 'Area ${s.originZone} to area ${s.destinationZone}, ${s.mode.label}, '
          '${s.distanceKm.toStringAsFixed(1)} km in about ${s.durationMinutes} min, '
          '${DateFormat('d MMM').format(s.hourStart)} around ${DateFormat('h a').format(s.hourStart)}. '
          'Sent to: ${region.name}. '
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
