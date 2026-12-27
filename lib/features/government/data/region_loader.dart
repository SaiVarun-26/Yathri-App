import 'dart:convert';

import 'package:flutter/services.dart';

import '../../trips/domain/zone.dart';
import '../domain/region.dart';
import '../domain/region_config.dart';
import '../regions/regions.dart';

/// Reads one of the app's GeoJSON files. Replaced in tests.
Future<String> Function(String path) readRegionFile = (path) async {
  final data = await rootBundle.load(path);
  return utf8.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
};

/// Loads a client's geography the first time it is needed. The portal loads
/// only the signed-in account's own.
abstract final class RegionLoader {
  static final _loading = <String, Future<Region>>{};

  static Future<Region> load(RegionConfig config) => _loading.putIfAbsent(config.id, () {
        final region = _read(config);
        // A failed read is forgotten, so the next attempt starts again.
        region.then<void>((_) {}, onError: (_) {
          _loading.remove(config.id);
        });
        return region;
      });

  /// Drops every map from memory.
  static void forget() => _loading.clear();

  static Future<Region> _read(RegionConfig config) async =>
      Region.parse(config, await readRegionFile(config.geoJson));

  /// The client a trip belongs to: the one it started in or, when it started
  /// outside every region, the one it ended in. Null when it touched none.
  ///
  /// Worked out on the phone from the same 1 km zones the summary contains, so
  /// it reveals nothing new. A trip only ever goes to one government.
  static Future<RegionConfig?> ofTrip(Zone origin, Zone destination) async =>
      await ofZone(origin) ?? await ofZone(destination);

  static Future<RegionConfig?> ofZone(Zone zone) async {
    final near = [
      for (final config in Regions.all)
        if (config.mayContain(zone)) await load(config),
    ];
    // Inside a border beats being close to one.
    for (final r in near) {
      if (r.at(zone.centerLat, zone.centerLng) != null) return r.config;
    }
    for (final r in near) {
      if (r.contains(zone)) return r.config;
    }
    return null;
  }
}
