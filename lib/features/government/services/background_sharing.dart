import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import '../../fuel/data/fuel_repository.dart';
import '../../settings/data/settings_repository.dart';
import '../../trips/data/mode_feedback_store.dart';
import '../../trips/data/trip_dto.dart';
import '../../trips/data/trip_local_source.dart';
import '../../trips/domain/mode_feedback.dart';
import '../../trips/providers/mode_providers.dart';
import '../data/gov_trip_uploader.dart';
import '../data/region_loader.dart';
import '../domain/anonymous_trip_summary.dart';

/// Sends anonymous summaries for trips that finished while the app was
/// closed, so the Government sees them now and not whenever the citizen next
/// opens FlowAtlas.
///
/// Runs in the foreground-service isolate. It follows the same rules as
/// `GovernmentSharingService`: explicit consent, only trips that began after
/// consent, and nothing but the anonymous summary. The trip then goes back to
/// the inbox marked as shared, and the app writes the transparency log entry
/// when it collects it.
class BackgroundSharing {
  BackgroundSharing({this._connect = _firebase});

  /// Gives the uploader, or null when nothing can be sent from here.
  final Future<GovTripUploader?> Function() _connect;

  static Future<GovTripUploader?> _firebase() async {
    if (!await FirebaseBootstrap.init()) return null; // not configured
    // The first anonymous sign-in happens in the app, with the user present.
    if (FirebaseAuth.instance.currentUser == null) return null;
    return FirebaseGovTripUploader(FirebaseDatabase.instance);
  }

  /// How long the app gets to collect a finished trip before the service
  /// takes over.
  static const grace = Duration(seconds: 30);

  /// Call once when the service starts.
  Future<void> recover() async {
    try {
      await PendingTripInbox.restoreAbandoned();
    } catch (e) {
      debugPrint('Could not restore waiting trips: $e');
    }
  }

  /// Returns true when nothing is left to send, false to try again later.
  /// Never throws.
  Future<bool> run() async {
    try {
      final waiting = await PendingTripInbox.waitingFor(grace);
      if (waiting.isEmpty) return true;

      // This isolate caches preferences separately from the app.
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final settings = await SettingsRepository().load();
      if (!settings.shareAnonymously) return true;

      final since = settings.consentSinceMs ?? 0;
      final eligible = waiting.where((t) => !t.shared && t.startMs >= since).toList();
      if (eligible.isEmpty) return true;

      final uploader = await _connect();
      if (uploader == null) return true;

      final vehicle = await FuelRepository().load();
      final refiner = ModeRefiner(
        feedbackStore: ModeFeedbackStore(),
        context: vehicle.configured
            ? ModeContext(ownsBike: vehicle.vehicleType.hasBike, ownsCar: vehicle.vehicleType.hasCar)
            : ModeContext.unknown,
      );

      var allSent = true;
      for (final dto in eligible) {
        if (!await PendingTripInbox.claim(dto.id)) continue; // the app has it
        var result = dto;
        try {
          final trip = (await refiner.refine([dto.toDomain()])).first;
          final region = await RegionLoader.ofTrip(trip.originZone, trip.destinationZone);
          if (region == null) continue; // no government here receives trips
          await uploader.upload(region, AnonymousTripSummary.fromTrip(trip, region.clock));
          result = TripDto.fromDomain(trip.copyWith(sharedWithGovernment: true));
        } catch (e) {
          debugPrint('Background share failed, will retry: $e');
          allSent = false;
        } finally {
          await PendingTripInbox.release(result);
        }
        if (!allSent) break; // offline: no point trying the rest now
      }
      return allSent;
    } catch (e) {
      debugPrint('Background sharing failed: $e');
      return false;
    }
  }
}
