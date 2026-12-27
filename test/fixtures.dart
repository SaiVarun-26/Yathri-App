import 'dart:io';

import 'package:yathri/features/government/data/region_loader.dart';
import 'package:yathri/features/government/domain/anonymous_trip_summary.dart';
import 'package:yathri/features/government/domain/officer.dart';
import 'package:yathri/features/government/domain/region.dart';
import 'package:yathri/features/government/domain/region_config.dart';
import 'package:yathri/features/trips/domain/track_point.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';
import 'package:yathri/features/trips/domain/trip.dart';
import 'package:yathri/features/trips/domain/zone.dart';

final guindy = Zone.fromLatLng(13.0080, 80.2130);
final velachery = Zone.fromLatLng(12.9790, 80.2210);
final egmore = Zone.fromLatLng(13.0790, 80.2610);
final salem = Zone.fromLatLng(11.6643, 78.1460);
final colombo = Zone.fromLatLng(6.9271, 79.8712);
final kandy = Zone.fromLatLng(7.2906, 80.6336);
final bengaluru = Zone.fromLatLng(12.9716, 77.5946);

/// Reads the region files straight from the project.
void useRegionFiles() => readRegionFile = (path) => File(path).readAsString();

Future<Region> loadRegion(RegionConfig config) {
  useRegionFiles();
  return RegionLoader.load(config);
}

Officer officer([Set<Permission> permissions = const {...Permission.values}]) => Officer(
      name: 'S. Kumar',
      government: 'Tamil Nadu Transport Authority',
      country: 'India',
      region: 'Tamil Nadu',
      permissions: permissions,
    );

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
Trip trip({String id = 'trip-id-1', bool shared = false, DateTime? start, Zone? from, Zone? to}) {
  final began = start ?? DateTime.utc(2026, 12, 27, 3, 47, 12); // 9:17:12 am in India
  return Trip(
    id: id,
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
    originZone: from ?? guindy,
    destinationZone: to ?? velachery,
    costInr: 23,
    sharedWithGovernment: shared,
  );
}
