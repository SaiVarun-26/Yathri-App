import 'package:flutter/foundation.dart';

/// Which installation of the portal this is, shown to officers so that a test
/// site is never mistaken for the real one.
enum PortalEnvironment {
  development('Development'),
  staging('Staging'),
  production('Production');

  const PortalEnvironment(this.label);
  final String label;

  /// Set when building: `--dart-define=YATHRI_ENVIRONMENT=staging`.
  static const _flag = String.fromEnvironment('YATHRI_ENVIRONMENT');

  static PortalEnvironment get current => choose(_flag, release: kReleaseMode);

  /// Development and production need no flag.
  @visibleForTesting
  static PortalEnvironment choose(String flag, {required bool release}) => flag.isEmpty
      ? (release ? production : development)
      : values.firstWhere(
          (e) => e.name == flag,
          orElse: () => throw ArgumentError.value(flag, 'YATHRI_ENVIRONMENT', 'must be one of ${values.map((e) => e.name).join(', ')}'),
        );
}
