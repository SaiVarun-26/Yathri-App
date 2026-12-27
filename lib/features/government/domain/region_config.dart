import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/local_clock.dart';
import '../../trips/domain/zone.dart';

/// The edges of a place, in degrees.
typedef GeoBox = ({double south, double west, double north, double east});

/// One level of a region's geography, such as its districts.
@immutable
class AreaLevel {
  const AreaLevel(this.one, this.many);

  /// "district" and "districts", for sentences.
  final String one;
  final String many;

  String get title => _capital(one);
  String get titleMany => _capital(many);

  static String _capital(String s) => '${s[0].toUpperCase()}${s.substring(1)}';
}

/// Everything that differs between one government client and the next.
///
/// The portal reads the rest of itself from here, so a new client is a new
/// config and its GeoJSON file, never a change to a page or chart. See
/// README.md, "Adding a government region".
@immutable
class RegionConfig {
  const RegionConfig({
    required this.country,
    this.state,
    required this.geoJson,
    required this.levels,
    required this.bounds,
    required this.defaultZoom,
    required this.clock,
    required this.numberLocale,
    required this.advisoryExample,
  });

  /// As written in the account's claims.
  final String country;

  /// The state or province, or null when the client is a whole country.
  final String? state;

  /// Boundaries, labels and towns, built by tool/regions.
  final String geoJson;

  /// The geography from the largest areas to the smallest. Clicking the map
  /// goes one level down; the last level opens as a heatmap.
  final List<AreaLevel> levels;

  final GeoBox bounds;

  /// Where the map starts before it has measured the screen. It can zoom out
  /// one step further than this.
  final double defaultZoom;

  final LocalClock clock;

  /// How large numbers are grouped: 1,23,456 or 123,456.
  final String numberLocale;

  /// Shown as a hint in the advisory form.
  final String advisoryExample;

  String get name => state ?? country;

  /// "india_tamil-nadu" or "sri-lanka".
  String get id => idFor(country, state);

  /// Where this client's data lives. Nothing else is stored under it, and no
  /// other client's account can read it.
  String get dataPath => 'regions/$id';

  AreaLevel get smallest => levels.last;

  String count(int n) => NumberFormat.decimalPattern(numberLocale).format(n);

  /// Quick test before the full boundary is loaded.
  bool mayContain(Zone zone) {
    const margin = 0.03; // zones on the coast can have their centre offshore
    return zone.centerLat > bounds.south - margin &&
        zone.centerLat < bounds.north + margin &&
        zone.centerLng > bounds.west - margin &&
        zone.centerLng < bounds.east + margin;
  }

  @override
  bool operator ==(Object other) => other is RegionConfig && other.id == id;

  @override
  int get hashCode => id.hashCode;

  /// database.rules.json works out the same id from an account's claims.
  /// Change one and the other must follow.
  static String idFor(String country, String? state) =>
      state == null ? _slug(country) : '${_slug(country)}_${_slug(state)}';

  static String _slug(String name) => name.toLowerCase().replaceAll(' ', '-');
}
