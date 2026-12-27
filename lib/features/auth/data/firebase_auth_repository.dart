import 'package:firebase_auth/firebase_auth.dart';

import '../domain/account.dart';
import '../domain/auth_repository.dart';
import 'google_identity.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth, this._google, {required this._discardGuest});

  final FirebaseAuth _auth;
  final GoogleIdentity _google;

  /// Removes the cloud copy of a guest whose session is about to be replaced.
  final Future<void> Function(String uid) _discardGuest;

  @override
  bool get available => true;

  @override
  Account? get current => _account(_auth.currentUser);

  @override
  Stream<Account?> get changes => _auth.authStateChanges().map(_account);

  @override
  Future<Account?> signInWithGoogle() async {
    final token = await _google.idToken();
    if (token == null) return null;
    final credential = GoogleAuthProvider.credential(idToken: token);
    try {
      final guest = _auth.currentUser;
      if (guest != null && guest.isAnonymous) {
        try {
          return _account((await guest.linkWithCredential(credential)).user);
        } on FirebaseAuthException catch (e) {
          if (e.code != 'credential-already-in-use' && e.code != 'email-already-in-use') rethrow;
          // They have used FlowAtlas with this account before. The trips on
          // this phone go to that account, so the temporary one is not needed.
          await _discard(guest);
        }
      }
      return _account((await _auth.signInWithCredential(credential)).user);
    } on FirebaseAuthException catch (e) {
      throw _failure(e);
    }
  }

  Future<void> _discard(User guest) async {
    try {
      await _discardGuest(guest.uid);
      await guest.delete();
    } catch (_) {
      // Nothing personal is left behind: a guest's session has no name.
    }
  }

  @override
  Future<String> guestSession() async {
    final existing = _auth.currentUser;
    if (existing != null) return existing.uid;
    return (await _auth.signInAnonymously()).user!.uid;
  }

  @override
  Future<SessionEnd?> check() async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) return null;
    try {
      await user.reload();
      return null;
    } on FirebaseAuthException catch (e) {
      return switch (e.code) {
        'user-disabled' || 'user-not-found' => SessionEnd.closed,
        'user-token-expired' || 'invalid-user-token' || 'user-token-revoked' => SessionEnd.expired,
        _ => null, // offline or a passing fault: the session stands
      };
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    await _google.signOut();
  }

  @override
  Future<bool> confirmIdentity() async {
    final token = await _google.idToken();
    if (token == null) return false;
    try {
      await _auth.currentUser!.reauthenticateWithCredential(GoogleAuthProvider.credential(idToken: token));
      return true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-mismatch') throw const SignInFailure('Choose the account you are signed in with.');
      throw _failure(e);
    }
  }

  @override
  Future<void> deleteAccount() async {
    await _auth.currentUser?.delete();
    await _google.signOut();
  }

  static SignInFailure _failure(FirebaseAuthException e) => switch (e.code) {
        'network-request-failed' => SignInFailure.offline,
        'user-disabled' => SignInFailure.blocked,
        'operation-not-allowed' => SignInFailure.unavailable,
        _ => SignInFailure.failed,
      };

  /// Null for a guest. An upgraded guest has no name of its own at first, so
  /// the Google details are read from the provider.
  static Account? _account(User? user) {
    if (user == null || user.isAnonymous) return null;
    String? first(String? own, String? Function(UserInfo) read) {
      for (final value in [own, ...user.providerData.map(read)]) {
        if (value != null && value.isNotEmpty) return value;
      }
      return null;
    }

    return Account(
      uid: user.uid,
      name: first(user.displayName, (p) => p.displayName) ?? '',
      email: first(user.email, (p) => p.email) ?? '',
      photoUrl: first(user.photoURL, (p) => p.photoURL),
    );
  }
}
