import 'package:flutter/foundation.dart';

import '../../trips/domain/zone.dart';

part 'tamil_nadu_districts.g.dart';

/// One of the 38 districts of Tamil Nadu, with its boundary.
@immutable
class District {
  const District(this.id, this.name, this.lat, this.lng, this._shapes);

  final String id;
  final String name;

  /// The point furthest from every border, where a label fits best.
  final double lat;
  final double lng;

  /// Boundary rings as encoded polylines, largest first.
  final List<String> _shapes;

  static List<District> get all => _districts;

  static District? byId(String? id) {
    for (final d in _districts) {
      if (d.id == id) return d;
    }
    return null;
  }

  static final _decoded = <District, List<List<(double, double)>>>{};
  static final _boxes = <District, ({double south, double west, double north, double east})>{};
  static final _byZone = <Zone, District?>{};

  /// Boundary rings as (latitude, longitude).
  List<List<(double, double)>> get rings =>
      _decoded.putIfAbsent(this, () => [for (final s in _shapes) _decode(s)]);

  ({double south, double west, double north, double east}) get bounds => _boxes.putIfAbsent(this, () {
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
      });

  bool contains(double lat, double lng) {
    final b = bounds;
    if (lat < b.south || lat > b.north || lng < b.west || lng > b.east) return false;
    return rings.any((r) => _inside(r, lat, lng));
  }

  /// The district at a point, or null outside the state.
  static District? at(double lat, double lng) {
    for (final d in _districts) {
      if (d.contains(lat, lng)) return d;
    }
    return null;
  }

  /// The district a 1 km zone belongs to. A zone on the coast can have its
  /// centre just offshore, so the nearest border within about 2 km counts too.
  static District? of(Zone zone) => _byZone.putIfAbsent(zone, () {
        final (lat, lng) = (zone.centerLat, zone.centerLng);
        final exact = at(lat, lng);
        if (exact != null) return exact;
        District? best;
        var nearest = 0.02 * 0.02;
        for (final d in _districts) {
          final b = d.bounds;
          if (lat < b.south - 0.02 || lat > b.north + 0.02 || lng < b.west - 0.02 || lng > b.east + 0.02) continue;
          for (final ring in d.rings) {
            for (var i = 0; i < ring.length; i++) {
              final gap = _gapSquared(lat, lng, ring[i], ring[(i + 1) % ring.length]);
              if (gap < nearest) {
                best = d;
                nearest = gap;
              }
            }
          }
        }
        return best;
      });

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

  /// Squared distance in degrees from a point to the line between [a] and [b].
  static double _gapSquared(double lat, double lng, (double, double) a, (double, double) b) {
    final dLat = b.$1 - a.$1;
    final dLng = b.$2 - a.$2;
    final length = dLat * dLat + dLng * dLng;
    final t = length == 0 ? 0.0 : (((lat - a.$1) * dLat + (lng - a.$2) * dLng) / length).clamp(0.0, 1.0);
    final y = lat - a.$1 - t * dLat;
    final x = lng - a.$2 - t * dLng;
    return x * x + y * y;
  }

  /// Google's encoded polyline format with three decimals.
  static List<(double, double)> _decode(String text) {
    final out = <(double, double)>[];
    var i = 0;
    var lat = 0;
    var lng = 0;
    int next() {
      var value = 0;
      var shift = 0;
      int part;
      do {
        part = text.codeUnitAt(i++) - 63;
        value |= (part & 0x1f) << shift;
        shift += 5;
      } while (part >= 0x20);
      return value.isOdd ? -(value >> 1) - 1 : value >> 1;
    }

    while (i < text.length) {
      lat += next();
      lng += next();
      out.add((lat / 1000, lng / 1000));
    }
    return out;
  }
}
