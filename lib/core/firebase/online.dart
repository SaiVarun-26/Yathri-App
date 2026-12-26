import 'package:firebase_database/firebase_database.dart';

/// Waits for a live connection to the database, or throws after [limit].
///
/// For writes that must be confirmed. Without this the SDK queues them while
/// offline and delivers them later, even after the user was told they failed.
Future<void> waitUntilOnline(FirebaseDatabase db, {Duration limit = const Duration(seconds: 8)}) =>
    db.ref('.info/connected').onValue.firstWhere((e) => e.snapshot.value == true).timeout(limit);
