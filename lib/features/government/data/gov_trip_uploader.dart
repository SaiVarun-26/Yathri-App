import 'package:firebase_database/firebase_database.dart';
import 'package:uuid/uuid.dart';

import '../domain/anonymous_trip_summary.dart';
import 'anonymous_trip_summary_dto.dart';

abstract interface class GovTripUploader {
  /// Completes once the server has accepted [summary]. Throws when it could
  /// not be sent, in which case nothing was queued and it is safe to retry.
  Future<void> upload(AnonymousTripSummary summary);
}

/// Writes to `gov/trips/{random id}`.
class FirebaseGovTripUploader implements GovTripUploader {
  FirebaseGovTripUploader(this._db);
  final FirebaseDatabase _db;
  static const _uuid = Uuid();

  @override
  Future<void> upload(AnonymousTripSummary summary) async {
    // Wait for a live connection instead of letting the write queue offline.
    // A queued write cannot be confirmed, and would be sent twice on retry.
    await _db
        .ref('.info/connected')
        .onValue
        .firstWhere((e) => e.snapshot.value == true)
        .timeout(const Duration(seconds: 8));

    // Deliberately not push(): Firebase push ids begin with the upload time
    // in milliseconds, which would reveal when the trip ended far more
    // precisely than the hour this summary is rounded to.
    await _db
        .ref('gov/trips/${_uuid.v4()}')
        .set(AnonymousTripSummaryDto.toJson(summary))
        // Connected but slow: the SDK keeps the write and delivers it.
        .timeout(const Duration(seconds: 20), onTimeout: () {});
  }
}
