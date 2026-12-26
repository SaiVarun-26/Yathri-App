import 'package:yathri/features/government/domain/anonymous_trip_summary.dart';
import 'package:yathri/features/trips/domain/track_point.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';
import 'package:yathri/features/trips/domain/trip.dart';
import 'package:yathri/features/trips/domain/zone.dart';

final guindy = Zone.fromLatLng(13.0080, 80.2130);
final velachery = Zone.fromLatLng(12.9790, 80.2210);
final egmore = Zone.fromLatLng(13.0790, 80.2610);
final salem = Zone.fromLatLng(11.6643, 78.1460);

AnonymousTripSummary summary({
  Zone? from,
  Zone? to,
  TransportMode mode = TransportMode.car,
  double km = 10,
  int minutes = 30,
  DateTime? at,
}) =>
    AnonymousTripSummary(
      originZone: from ?? guindy,
      destinationZone: to ?? velachery,
      mode: mode,
      distanceKm: km,
      hourStart: at ?? DateTime(2026, 12, 21, 9),
      durationMinutes: minutes,
    );

/// A trip whose exact values all differ from their rounded ones.
Trip trip({bool shared = false, DateTime? start}) {
  final began = start ?? DateTime.utc(2026, 12, 27, 3, 47, 12); // 9:17:12 am in India
  return Trip(
    id: 'trip-id-1',
    startTime: began,
    endTime: began.add(const Duration(minutes: 22, seconds: 40)),
    mode: TransportMode.bus,
    modeConfidence: 0.83,
    distanceMeters: 8260,
    maxSpeedMps: 13.7,
    movingSeconds: 1100,
    route: [
      TrackPoint(lat: 13.008123, lng: 80.213456, time: began),
      TrackPoint(lat: 12.979321, lng: 80.221654, time: began.add(const Duration(minutes: 22))),
    ],
    originZone: guindy,
    destinationZone: velachery,
    costInr: 23,
    sharedWithGovernment: shared,
  );
}
