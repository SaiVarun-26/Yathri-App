import 'package:firebase_database/firebase_database.dart';
import 'package:uuid/uuid.dart';

import '../../../core/firebase/online.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/region_config.dart';
import 'anonymous_trip_summary_dto.dart';

abstract interface class GovTripUploader {
  /// Completes once the server has accepted [summary] for the government of
  /// [region]. Throws when it could not be sent, in which case nothing was
  /// queued and it is safe to retry.
  Future<void> upload(RegionConfig region, AnonymousTripSummary summary);
}

/// Opens the connection for each upload, so that nothing is set up for people
/// who do not share.
class LinkedGovTripUploader implements GovTripUploader {
  LinkedGovTripUploader(this._open);
  final Future<FirebaseDatabase?> Function() _open;

  @override
  Future<void> upload(RegionConfig region, AnonymousTripSummary summary) async {
    final db = await _open();
    if (db == null) throw StateError('No connection for anonymous summaries');
    await FirebaseGovTripUploader(db).upload(region, summary);
  }
}

/// Writes to `regions/{client}/trips/{random id}`.
class FirebaseGovTripUploader implements GovTripUploader {
  FirebaseGovTripUploader(this._db);
  final FirebaseDatabase _db;
  static const _uuid = Uuid();

  @override
  Future<void> upload(RegionConfig region, AnonymousTripSummary summary) async {
    // Wait for a live connection instead of letting the write queue offline.
    // A queued write cannot be confirmed, and would be sent twice on retry.
    await waitUntilOnline(_db);

    // Deliberately not push(): Firebase push ids begin with the upload time
    // in milliseconds, which would reveal when the trip ended far more
    // precisely than the hour this summary is rounded to.
    await _db
        .ref('${region.dataPath}/trips/${_uuid.v4()}')
        .set(AnonymousTripSummaryDto.toJson(summary, region.clock))
        // Connected but slow: the SDK keeps the write and delivers it.
        .timeout(const Duration(seconds: 20), onTimeout: () {});
  }
}
