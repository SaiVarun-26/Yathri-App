import 'package:flutter/foundation.dart';

import '../regions/regions.dart';
import 'region_config.dart';

/// What an officer may do, as named in the account's claims.
enum Permission {
  /// Open the dashboard. The database rules demand it for reading any trip.
  dashboardRead('dashboard.read'),

  /// The analysis pages and their exports.
  analyticsRead('analytics.read'),

  /// The map.
  heatmapRead('heatmap.read'),

  /// Publish and withdraw public notices. Checked by the database rules too.
  advisoriesWrite('advisories.write');

  const Permission(this.claim);
  final String claim;
}

/// A government account's profile. Only the project's administrator can write
/// it, as custom claims that Firebase signs into every token:
///
///   {"role": "government", "country": "India", "region": "Tamil Nadu",
///    "displayName": "Tamil Nadu Transport Authority",
///    "permissions": ["dashboard.read", "analytics.read", "heatmap.read"]}
///
/// The database rules check the same claims on the server, so changing them in
/// a browser shows different buttons at most, never different data.
@immutable
class Officer {
  const Officer({
    required this.name,
    required this.government,
    required this.country,
    required this.region,
    this.permissions = const {},
  });

  static const role = 'government';

  /// The person's own name, or the email address of an account without one.
  final String name;

  /// "Tamil Nadu Transport Authority".
  final String government;
  final String country;

  /// "Tamil Nadu", or [RegionConfig.national] for the whole country.
  final String region;
  final Set<Permission> permissions;

  String get roleName => 'Government officer';
  String get place => region == RegionConfig.national ? country : '$region, $country';
  bool can(Permission permission) => permissions.contains(permission);

  /// Null unless the claims are complete and of the right kind.
  static Officer? of(Map<String, dynamic>? claims, {String? name, String? email}) {
    if (claims == null || claims['role'] != role) return null;
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    final country = text(claims['country']);
    final region = text(claims['region']);
    if (country == null || region == null) return null;
    final granted = claims['permissions'];
    return Officer(
      name: text(name) ?? text(email) ?? 'Officer',
      government: text(claims['displayName']) ?? country,
      country: country,
      region: region.toLowerCase() == RegionConfig.national.toLowerCase() ? RegionConfig.national : region,
      permissions: {
        if (granted is List)
          for (final p in Permission.values)
            if (granted.contains(p.claim)) p,
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Officer &&
      other.name == name &&
      other.government == government &&
      other.country == country &&
      other.region == region &&
      setEquals(other.permissions, permissions);

  @override
  int get hashCode => Object.hash(name, government, country, region, permissions.length);
}

/// What a signed-in account may open.
sealed class PortalAccess {
  const PortalAccess();

  /// Decided by the claims alone. Nothing on the page can influence it.
  factory PortalAccess.of(Map<String, dynamic>? claims, {String? name, String? email}) {
    final officer = Officer.of(claims, name: name, email: email);
    if (officer == null) return const NotGovernment();
    if (!officer.can(Permission.dashboardRead)) return NotPermitted(officer);
    final config = Regions.byId(RegionConfig.idFor(officer.country, officer.region));
    return config == null ? NotSetUp(officer) : Granted(officer, config);
  }
}

/// The dashboard of one region, and only that one.
class Granted extends PortalAccess {
  const Granted(this.officer, this.region);
  final Officer officer;
  final RegionConfig region;
}

/// Not a government account.
class NotGovernment extends PortalAccess {
  const NotGovernment();
}

/// A government account that may not open the dashboard.
class NotPermitted extends PortalAccess {
  const NotPermitted(this.officer);
  final Officer officer;
}

/// A government whose region has no dashboard yet.
class NotSetUp extends PortalAccess {
  const NotSetUp(this.officer);
  final Officer officer;
}
