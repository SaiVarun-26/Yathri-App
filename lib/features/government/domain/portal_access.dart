import 'package:flutter/foundation.dart';

import '../regions/regions.dart';
import 'region_config.dart';

/// What a signed-in account may open, read from its custom claims:
///
///   {"role": "government_admin", "country": "India", "state": "Tamil Nadu"}
///   {"role": "government_admin", "country": "Sri Lanka"}
///
/// This only chooses the dashboard. What the account can read is decided by
/// the database rules, from the same claims.
@immutable
class PortalAccess {
  const PortalAccess._({this.place, this.region});

  static const role = 'government_admin';

  /// "Tamil Nadu, India", or null when the account is not a government one.
  final String? place;

  /// The client the account belongs to, or null when it has no dashboard.
  final RegionConfig? region;

  factory PortalAccess.of(Map<String, dynamic>? claims) {
    if (claims == null || claims['role'] != role) return const PortalAccess._();
    return switch ((claims['country'], claims['state'])) {
      (final String country, final String state) => PortalAccess._(
          place: '$state, $country',
          region: Regions.byId(RegionConfig.idFor(country, state)),
        ),
      (final String country, null) => PortalAccess._(
          place: country,
          region: Regions.byId(RegionConfig.idFor(country, null)),
        ),
      _ => const PortalAccess._(),
    };
  }
}
