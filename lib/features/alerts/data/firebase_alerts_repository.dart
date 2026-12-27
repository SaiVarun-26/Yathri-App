import 'package:firebase_database/firebase_database.dart';

import '../../../core/firebase/online.dart';
import '../../government/domain/region_config.dart';
import '../domain/local_alert.dart';

/// One government's public alerts, at `regions/{client}/alerts`: citizens read
/// them, that client's portal posts them.
class FirebaseAlertsRepository implements AlertsRepository, AlertsPublisher {
  FirebaseAlertsRepository(this._db, RegionConfig region) : _path = '${region.dataPath}/alerts';
  final FirebaseDatabase _db;
  final String _path;

  @override
  Stream<List<LocalAlert>> watch() {
    return _db.ref(_path).orderByChild('issuedAt').limitToLast(30).onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return const <LocalAlert>[];
      final alerts = <LocalAlert>[];
      raw.forEach((key, value) {
        if (value is! Map) return;
        final issued = (value['issuedAt'] as num?)?.toInt();
        if (issued == null) return;
        alerts.add(LocalAlert(
          id: key as String,
          type: AlertType.values.firstWhere(
            (t) => t.name == value['type'],
            orElse: () => AlertType.roadClosure,
          ),
          title: value['title'] as String? ?? 'Alert',
          message: value['message'] as String? ?? '',
          issuedAt: DateTime.fromMillisecondsSinceEpoch(issued),
          expiresAt: (value['expiresAt'] as num?) == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch((value['expiresAt'] as num).toInt()),
        ));
      });
      alerts.sort((a, b) => b.issuedAt.compareTo(a.issuedAt));
      return alerts;
    });
  }

  // Unlike trips, an alert must not sit in an offline queue and surface
  // hours later, so both writes need a live connection and fail loudly.
  static const _timeout = Duration(seconds: 12);

  @override
  Future<void> publish({
    required AlertType type,
    required String title,
    required String message,
    required DateTime expiresAt,
  }) async {
    await waitUntilOnline(_db);
    await _db.ref(_path).push().set({
      'type': type.name,
      'title': title,
      'message': message,
      'issuedAt': ServerValue.timestamp,
      'expiresAt': expiresAt.millisecondsSinceEpoch,
    }).timeout(_timeout);
  }

  @override
  Future<void> withdraw(String id) async {
    await waitUntilOnline(_db);
    await _db.ref('$_path/$id').remove().timeout(_timeout);
  }
}
