import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';

/// The connection that carries anonymous trip summaries, and nothing else.
///
/// It is a Firebase app of its own with an anonymous session of its own, so a
/// summary never travels over the connection of someone's Google account. What
/// is sent has no name in it either; this makes sure that nothing about how it
/// arrives could tie the two together.
abstract final class AnonymousLink {
  static const _name = 'anonymous-summaries';

  static Future<FirebaseApp> _app() async {
    for (final app in Firebase.apps) {
      if (app.name == _name) return app;
    }
    return Firebase.initializeApp(name: _name, options: DefaultFirebaseOptions.currentPlatform);
  }

  /// The database over the anonymous connection. Null when there is no session
  /// yet and [start] is false. Throws when a session cannot be started now,
  /// such as when offline.
  static Future<FirebaseDatabase?> open({bool start = true}) async {
    final app = await _app();
    final auth = FirebaseAuth.instanceFor(app: app);
    if (auth.currentUser == null) {
      if (!start) return null;
      await auth.signInAnonymously();
    }
    return FirebaseDatabase.instanceFor(app: app, databaseURL: app.options.databaseURL);
  }

  /// Ends the session for good, when someone deletes their account.
  static Future<void> forget() async {
    try {
      await FirebaseAuth.instanceFor(app: await _app()).currentUser?.delete();
    } catch (e) {
      debugPrint('Anonymous session not removed: $e');
    }
  }
}
