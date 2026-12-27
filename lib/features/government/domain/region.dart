import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../trips/domain/zone.dart';
import 'region_config.dart';

/// One province, district or other administrative area, with its boundary.
class Area {
  Area._({
    required this.id,
    required this.name,
    required this.level,
    required this.parent,
    required this.lat,
    required this.lng,
    required this.rings,
  }) : bounds = _boxAround(rings);

  final String id;
  final String name;

  /// Which of [RegionConfig.levels] this is.
  final int level;

  /// The larger area it is part of, or null on the first level.
  final Area? parent;

  /// The point furthest from every border, where a label fits best.
  final double lat;
  final double lng;

  /// Boundary rings as (latitude, longitude), largest first.
  final List<List<(double, double)>> rings;
  final GeoBox bounds;

  /// This area, or the larger one it is part of, at [level]. Null when that
  /// level is smaller than this one.
  Area? atLevel(int level) => level == this.level ? this : parent?.atLevel(level);

  bool isWithin(Area other) => this == other || (parent?.isWithin(other) ?? false);

  bool contains(double lat, double lng) {
    final b = bounds;
    if (lat < b.south || lat > b.north || lng < b.west || lng > b.east) return false;
    return rings.any((r) => _inside(r, lat, lng));
  }

  static GeoBox _boxAround(List<List<(double, double)>> rings) {
    var (south, west, north, east) = (90.0, 180.0, -90.0, -180.0);
    for (final ring in rings) {
      for (final (lat, lng) in ring) {
        if (lat < south) south = lat;
        if (lat > north) north = lat;
        if (lng < west) west = lng;
        if (lng > east) east = lng;
      }
    }
    return (south: south, west: west, north: north, east: east);
  }

  static bool _inside(List<(double, double)> ring, double lat, double lng) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final (aLat, aLng) = ring[i];
      final (bLat, bLng) = ring[j];
      if ((aLat > lat) != (bLat > lat) && lng < (bLng - aLng) * (lat - aLat) / (bLat - aLat) + aLng) {
        inside = !inside;
      }
    }
    return inside;
  }

  /// Squared distance in degrees from a point to the nearest border.
  double _gapSquared(double lat, double lng) {
    var nearest = double.infinity;
    for (final ring in rings) {
      for (var i = 0; i < ring.length; i++) {
        final (aLat, aLng) = ring[i];
        final (bLat, bLng) = ring[(i + 1) % ring.length];
        final dLat = bLat - aLat;
        final dLng = bLng - aLng;
        final length = dLat * dLat + dLng * dLng;
        final t = length == 0 ? 0.0 : (((lat - aLat) * dLat + (lng - aLng) * dLng) / length).clamp(0.0, 1.0);
        final y = lat - aLat - t * dLat;
        final x = lng - aLng - t * dLng;
        nearest = math.min(nearest, x * x + y * y);
      }
    }
    return nearest;
  }
}

/// A large town: a centre and the radius that covers its built-up area. Used
/// to name areas and to place the sample data.
@immutable
class City {
  const City(this.name, this.lat, this.lng, this.radiusKm);

  final String name;
  final double lat;
  final double lng;
  final double radiusKm;
}

/// A well-known neighbourhood, used to give a 1 km zone a readable name.
@immutable
class Locality {
  const Locality(this.name, this.lat, this.lng);
  final String name;
  final double lat;
  final double lng;
}

/// One client's geography: its [config] with the boundaries and place names
/// from its GeoJSON file. Turns anonymous zones into areas and names a planner
/// recognises without sending anything to a geocoding service.
class Region {
  Region._(this.config, this.areas, this.cities, this.localities);

  final RegionConfig config;

  /// Every area at every level, larger levels first.
  final List<Area> areas;
  final List<City> cities;
  final List<Locality> localities;

  String get name => config.name;

  factory Region.parse(RegionConfig config, String geoJson) {
    final areas = <Area>[];
    final byId = <String, Area>{};
    final cities = <City>[];
    final localities = <Locality>[];

    for (final f in ((jsonDecode(geoJson) as Map)['features'] as List).cast<Map>()) {
      final p = f['properties'] as Map;
      final at = (f['geometry'] as Map)['coordinates'] as List;
      double number(Object? n) => (n! as num).toDouble();
      switch (p['kind']) {
        case 'area':
          final label = p['label'] as List;
          final area = Area._(
            id: p['id'] as String,
            name: p['name'] as String,
            level: p['level'] as int,
            parent: p['parent'] == null ? null : byId[p['parent']]!,
            lat: number(label[1]),
            lng: number(label[0]),
            rings: [
              for (final polygon in at.cast<List>())
                () {
                  final ring = (polygon.first as List).cast<List>();
                  // GeoJSON repeats the first point at the end.
                  return [for (final c in ring.take(ring.length - 1)) (number(c[1]), number(c[0]))];
                }(),
            ],
          );
          areas.add(area);
          byId[area.id] = area;
        case 'city':
          cities.add(City(p['name'] as String, number(at[1]), number(at[0]), number(p['radiusKm'])));
        case 'place':
          localities.add(Locality(p['name'] as String, number(at[1]), number(at[0])));
      }
    }
    for (var level = 0; level < config.levels.length; level++) {
      if (!areas.any((a) => a.level == level)) {
        throw FormatException('${config.geoJson} has no ${config.levels[level].many}');
      }
    }
    return Region._(config, List.unmodifiable(areas), cities, localities);
  }

  late final List<List<Area>> _byLevel = [
    for (var level = 0; level < config.levels.length; level++) [for (final a in areas) if (a.level == level) a],
  ];
  final _children = <Area, List<Area>>{};

  /// The areas trips are counted in: the last level, such as districts.
  List<Area> get smallest => _byLevel.last;

  /// The areas directly inside [parent], or the first level when it is null.
  /// Empty when [parent] has nothing smaller than itself but 1 km zones.
  List<Area> childrenOf(Area? parent) => parent == null
      ? _byLevel.first
      : _children.putIfAbsent(parent, () => [for (final a in areas) if (a.parent == parent) a]);

  /// The level shown inside [parent], such as provinces in the whole country.
  AreaLevel levelInside(Area? parent) =>
      config.levels[math.min(parent == null ? 0 : parent.level + 1, config.levels.length - 1)];

  Area? byId(String? id) {
    for (final a in areas) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// The smallest area at a point, or null outside the region.
  Area? at(double lat, double lng) {
    for (final a in smallest) {
      if (a.contains(lat, lng)) return a;
    }
    return null;
  }

  // Zones repeat across thousands of trips, so each is looked up once.
  final _byZone = <Zone, Area?>{};
  final _nameCache = <Zone, String>{};

  /// The smallest area a 1 km zone belongs to. A zone on the coast can have
  /// its centre just offshore, so the nearest border within about 2 km counts
  /// too.
  Area? of(Zone zone) => _byZone.putIfAbsent(zone, () {
        final (lat, lng) = (zone.centerLat, zone.centerLng);
        final exact = at(lat, lng);
        if (exact != null || !config.mayContain(zone)) return exact;
        const reach = 0.02;
        Area? best;
        var nearest = reach * reach;
        for (final a in smallest) {
          final b = a.bounds;
          if (lat < b.south - reach || lat > b.north + reach || lng < b.west - reach || lng > b.east + reach) continue;
          final gap = a._gapSquared(lat, lng);
          if (gap < nearest) (best, nearest) = (a, gap);
        }
        return best;
      });

  bool contains(Zone zone) => of(zone) != null;

  /// A locality only names zones this close to it.
  static const _localityReachKm = 3.0;

  /// A readable name for a zone: "Guindy", "Guindy NE", "Salem, 4 km S".
  String nameOf(Zone zone) => _nameCache.putIfAbsent(zone, () {
        Locality? near;
        var nearKm = _localityReachKm;
        for (final l in localities) {
          final km = _km(zone.centerLat, zone.centerLng, l.lat, l.lng);
          if (km < nearKm) (near, nearKm) = (l, km);
        }
        if (near != null) {
          return Zone.fromLatLng(near.lat, near.lng) == zone
              ? near.name
              : '${near.name} ${_compass(near.lat, near.lng, zone)}';
        }

        City? city;
        var cityKm = double.infinity;
        for (final c in cities) {
          final km = _km(zone.centerLat, zone.centerLng, c.lat, c.lng);
          if (km < cityKm) (city, cityKm) = (c, km);
        }
        // Far from every listed city, the district says more.
        final area = cityKm > 12 ? of(zone) : null;
        final (name, lat, lng) = area != null
            ? ('${area.name} ${config.smallest.one}', area.lat, area.lng)
            : city != null
                ? (city.name, city.lat, city.lng)
                : (this.name, smallest.first.lat, smallest.first.lng);
        final km = _km(zone.centerLat, zone.centerLng, lat, lng);
        if (km < 1) return '$name centre';
        return '$name, ${config.distance(km)} ${_compass(lat, lng, zone)}';
      });

  static String _compass(double lat, double lng, Zone zone) {
    const points = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final dy = zone.centerLat - lat;
    final dx = (zone.centerLng - lng) * math.cos(lat * math.pi / 180);
    final degrees = (math.atan2(dx, dy) * 180 / math.pi + 360) % 360;
    return points[(degrees / 45).round() % 8];
  }

  /// Flat-earth distance. Accurate to well under 1% at city scale and much
  /// cheaper than haversine across thousands of trips.
  static double _km(double lat1, double lng1, double lat2, double lng2) {
    const kmPerDegree = 111.195;
    final dy = (lat1 - lat2) * kmPerDegree;
    final dx = (lng1 - lng2) * kmPerDegree * math.cos((lat1 + lat2) / 2 * math.pi / 180);
    return math.sqrt(dx * dx + dy * dy);
  }
}
