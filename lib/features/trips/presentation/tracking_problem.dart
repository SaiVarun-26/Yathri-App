import '../services/tracking_service.dart';

/// Why detection could not start, and what the user can do about it.
class TrackingProblem {
  const TrackingProblem._(this.message, this.button, [this.open]);
  final String message;
  final String button;

  /// Opens the setting that needs changing. Null when asking again is enough.
  final Future<void> Function()? open;

  static TrackingProblem? of(TrackingPermissionResult? result, TrackingService Function() service) => switch (result) {
        null || TrackingPermissionResult.granted => null,
        TrackingPermissionResult.denied =>
          const TrackingProblem._('FlowAtlas needs location access to notice your trips.', 'Turn on detection'),
        TrackingPermissionResult.deniedForever => TrackingProblem._(
            'Location is blocked for FlowAtlas. Allow it in the app\'s settings.', 'Open settings', service().openAppSettings),
        TrackingPermissionResult.locationServicesOff => TrackingProblem._(
            'Your phone\'s location is off. Turn it on to detect trips.', 'Turn on location', service().openLocationSettings),
      };
}
