import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../trips/domain/zone.dart';

/// An urban area the portal reports on: a centre and the radius that covers
/// its continuous built-up area.
@immutable
class City {
  const City(this.id, this.name, this.lat, this.lng, this.radiusKm);

  final String id;
  final String name;
  final double lat;
  final double lng;
  final double radiusKm;
}

/// A well-known neighbourhood, used only to give a 1 km zone a readable name.
@immutable
class _Locality {
  const _Locality(this.name, this.lat, this.lng);
  final String name;
  final double lat;
  final double lng;
}

/// Offline gazetteer for the state. Turns anonymous zone cells into names a
/// planner recognises without sending anything to a geocoding service.
abstract final class TamilNadu {
  static const south = 8.07;
  static const north = 13.57;
  static const west = 76.23;
  static const east = 80.35;

  static const cities = <City>[
    City('chennai', 'Chennai', 13.0600, 80.2200, 30),
    City('coimbatore', 'Coimbatore', 11.0168, 76.9558, 18),
    City('madurai', 'Madurai', 9.9252, 78.1198, 15),
    City('tiruchirappalli', 'Tiruchirappalli', 10.7905, 78.7047, 14),
    City('salem', 'Salem', 11.6643, 78.1460, 12),
    City('tiruppur', 'Tiruppur', 11.1085, 77.3411, 12),
    City('erode', 'Erode', 11.3410, 77.7172, 10),
    City('tirunelveli', 'Tirunelveli', 8.7139, 77.7567, 11),
    City('vellore', 'Vellore', 12.9165, 79.1325, 11),
    City('thoothukudi', 'Thoothukudi', 8.7642, 78.1348, 10),
    City('dindigul', 'Dindigul', 10.3673, 77.9803, 8),
    City('thanjavur', 'Thanjavur', 10.7870, 79.1378, 9),
    City('nagercoil', 'Nagercoil', 8.1833, 77.4119, 9),
    City('hosur', 'Hosur', 12.7409, 77.8253, 9),
    City('kanchipuram', 'Kanchipuram', 12.8342, 79.7036, 9),
    City('cuddalore', 'Cuddalore', 11.7480, 79.7714, 8),
    City('kumbakonam', 'Kumbakonam', 10.9617, 79.3881, 7),
    City('karur', 'Karur', 10.9601, 78.0766, 8),
    City('tiruvannamalai', 'Tiruvannamalai', 12.2253, 79.0747, 8),
    City('udhagamandalam', 'Udhagamandalam', 11.4102, 76.6950, 7),
  ];

  static const _localities = <_Locality>[
    // Chennai
    _Locality('George Town', 13.0950, 80.2890),
    _Locality('Egmore', 13.0790, 80.2610),
    _Locality('T. Nagar', 13.0410, 80.2340),
    _Locality('Mylapore', 13.0330, 80.2680),
    _Locality('Adyar', 13.0060, 80.2570),
    _Locality('Guindy', 13.0080, 80.2130),
    _Locality('Velachery', 12.9790, 80.2210),
    _Locality('Anna Nagar', 13.0850, 80.2100),
    _Locality('Koyambedu', 13.0690, 80.1950),
    _Locality('Perambur', 13.1170, 80.2330),
    _Locality('Madhavaram', 13.1490, 80.2300),
    _Locality('Tiruvottiyur', 13.1600, 80.3010),
    _Locality('Ambattur', 13.1140, 80.1550),
    _Locality('Avadi', 13.1150, 80.1010),
    _Locality('Porur', 13.0360, 80.1580),
    _Locality('Poonamallee', 13.0480, 80.0950),
    _Locality('Meenambakkam', 12.9870, 80.1760),
    _Locality('Pallavaram', 12.9680, 80.1500),
    _Locality('Chromepet', 12.9520, 80.1400),
    _Locality('Tambaram', 12.9250, 80.1170),
    _Locality('Medavakkam', 12.9200, 80.1920),
    _Locality('Thoraipakkam', 12.9420, 80.2360),
    _Locality('Sholinganallur', 12.9010, 80.2280),
    _Locality('Siruseri', 12.8330, 80.2200),
    _Locality('Vandalur', 12.8920, 80.0810),
    // Coimbatore
    _Locality('Gandhipuram', 11.0180, 76.9670),
    _Locality('R.S. Puram', 11.0080, 76.9480),
    _Locality('Peelamedu', 11.0270, 77.0030),
    _Locality('Singanallur', 10.9990, 77.0290),
    _Locality('Ukkadam', 10.9890, 76.9600),
    _Locality('Saravanampatti', 11.0790, 77.0020),
    // Madurai
    _Locality('Periyar', 9.9157, 78.1118),
    _Locality('Mattuthavani', 9.9440, 78.1560),
    _Locality('Thiruparankundram', 9.8810, 78.0730),
    // Tiruchirappalli
    _Locality('Srirangam', 10.8620, 78.6900),
    _Locality('Thillai Nagar', 10.8280, 78.6830),
    _Locality('Cantonment', 10.7990, 78.6800),
  ];

  /// A locality only names zones this close to it.
  static const _localityReachKm = 3.0;

  // Zones repeat across thousands of trips, so each is resolved once.
  static final _cityCache = <Zone, City?>{};
  static final _nameCache = <Zone, String>{};

  static City? cityById(String? id) {
    for (final c in cities) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// The city whose urban area contains [zone], or null outside all of them.
  static City? cityOf(Zone zone) => _cityCache.putIfAbsent(zone, () {
        City? best;
        var bestShare = 1.0;
        for (final c in cities) {
          final share = _km(zone.centerLat, zone.centerLng, c.lat, c.lng) / c.radiusKm;
          if (share <= bestShare) {
            best = c;
            bestShare = share;
          }
        }
        return best;
      });

  /// A readable name for a zone: "Guindy", "Guindy NE", "Salem, 4 km S".
  static String nameOf(Zone zone) => _nameCache.putIfAbsent(zone, () {
        _Locality? near;
        var nearKm = _localityReachKm;
        for (final l in _localities) {
          final km = _km(zone.centerLat, zone.centerLng, l.lat, l.lng);
          if (km < nearKm) {
            near = l;
            nearKm = km;
          }
        }
        if (near != null) {
          return Zone.fromLatLng(near.lat, near.lng) == zone
              ? near.name
              : '${near.name} ${_compass(near.lat, near.lng, zone)}';
        }

        var city = cities.first;
        var cityKm = double.infinity;
        for (final c in cities) {
          final km = _km(zone.centerLat, zone.centerLng, c.lat, c.lng);
          if (km < cityKm) {
            city = c;
            cityKm = km;
          }
        }
        if (cityKm < 1) return '${city.name} centre';
        return '${city.name}, ${cityKm.round()} km ${_compass(city.lat, city.lng, zone)}';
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
