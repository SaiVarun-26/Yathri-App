import 'package:firebase_database/firebase_database.dart';

import '../../../core/firebase/online.dart';
import '../domain/account.dart';
import '../domain/user_profile.dart';

/// The person's own profile at `users/{uid}/profile`.
class ProfileRepository {
  ProfileRepository(this._db);
  final FirebaseDatabase _db;

  DatabaseReference _profile(String uid) => _db.ref('users/$uid/profile');

  /// Records a sign-in: creates the profile the first time and brings it up to
  /// date after that. Needs a connection, because whether this is the first
  /// time is for the server to say. [country] is null unless they chose one.
  Future<void> recordSignIn(Account account, {required String? country, required bool consent}) async {
    await waitUntilOnline(_db);
    final ref = _profile(account.uid);
    final known = UserProfile.tryParse((await ref.get()).value);
    if (known == null) {
      await ref.set({
        ...UserProfile.identityOf(account),
        'country': country ?? Countries.suggestion(),
        'consent': consent,
        'createdAt': ServerValue.timestamp,
        'lastLogin': ServerValue.timestamp,
      });
    } else {
      await ref.update({
        ...UserProfile.identityOf(account),
        'country': ?country,
        'consent': consent,
        'lastLogin': ServerValue.timestamp,
      });
    }
  }

  Future<UserProfile?> load(String uid) async =>
      UserProfile.tryParse((await _profile(uid).get().timeout(const Duration(seconds: 15))).value);

  Future<void> setCountry(String uid, String country) => _profile(uid).update({'country': country});

  Future<void> setConsent(String uid, bool consent) => _profile(uid).update({'consent': consent});

  /// Removes everything FlowAtlas holds for this account: the profile and the
  /// trip backup. Completes once the server has done so.
  Future<void> deleteEverything(String uid) async {
    await waitUntilOnline(_db);
    await _db.ref('users/$uid').remove().timeout(const Duration(seconds: 20));
  }
}
