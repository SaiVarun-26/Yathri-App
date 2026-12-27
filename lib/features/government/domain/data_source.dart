import 'package:flutter/foundation.dart';

/// Where the dashboard's trips come from. Only ever one of the two.
enum DataSource {
  live('Live Data'),
  sample('Sample Data');

  const DataSource(this.label);
  final String label;

  /// Set when building: `--dart-define=YATHRI_PORTAL_DATA=sample` or `live`.
  static const _flag = String.fromEnvironment('YATHRI_PORTAL_DATA');

  /// What a signed-in officer sees first: sample data while developing and
  /// live data in a release build, unless the flag says otherwise.
  static DataSource get initial => choose(_flag, release: kReleaseMode);

  @visibleForTesting
  static DataSource choose(String flag, {required bool release}) => switch (flag) {
        'live' => live,
        'sample' => sample,
        '' => release ? live : sample,
        _ => throw ArgumentError.value(flag, 'YATHRI_PORTAL_DATA', 'must be "live" or "sample"'),
      };
}

/// The state of the live feed, for the officer reading the screen.
enum LiveStatus {
  connecting('Connecting…'),
  connected('Connected to Live Data'),
  waiting('Waiting for first trip…'),
  offline('Firebase Offline'),
  refused('Live Data Refused');

  const LiveStatus(this.label);
  final String label;
}
