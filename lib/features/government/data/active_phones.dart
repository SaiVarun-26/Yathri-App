import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';

/// How many phones shared trips on each day.
///
/// One number per day at `gov/active/{yyyyMMdd}` and nothing else. A phone adds
/// 1 without saying who it is, so the total cannot be broken down into people
/// or matched to trips.
abstract interface class ActivePhones {
  Future<void> addOne(DateTime day);
  Stream<Map<DateTime, int>> watch();
}

class FirebaseActivePhones implements ActivePhones {
  FirebaseActivePhones(this._db);
  final FirebaseDatabase _db;

  static final _format = DateFormat('yyyyMMdd');

  @override
  Future<void> addOne(DateTime day) => _db
      .ref('gov/active/${_format.format(day)}')
      .set(ServerValue.increment(1))
      .timeout(const Duration(seconds: 20));

  /// The last few weeks, by day.
  @override
  Stream<Map<DateTime, int>> watch() => _db.ref('gov/active').orderByKey().limitToLast(31).onValue.map((event) {
        final raw = event.snapshot.value;
        final out = <DateTime, int>{};
        if (raw is! Map) return out;
        for (final MapEntry(:key, :value) in raw.entries) {
          final day = DateTime.tryParse('$key');
          if (day != null && value is num) out[day] = value.toInt();
        }
        return out;
      });
}
