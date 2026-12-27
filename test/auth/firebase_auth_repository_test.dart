import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/auth/data/firebase_auth_repository.dart';
import 'package:yathri/features/auth/data/google_identity.dart';
import 'package:yathri/features/auth/domain/account.dart';
import 'package:yathri/features/auth/domain/auth_repository.dart';

class _Google extends Fake implements GoogleIdentity {
  String? token = 'token';
  @override
  Future<String?> idToken() async => token;
  @override
  Future<void> signOut() async {}
}

class _Info extends Fake implements UserInfo {
  @override
  String? get displayName => 'Asha Raman';
  @override
  String? get email => 'asha@example.com';
  @override
  String? get photoURL => 'https://example.com/a.jpg';
}

class _User extends Fake implements User {
  _User(this.uid, {this.isAnonymous = false, this.linkError, this.reloadError});
  @override
  final String uid;
  @override
  final bool isAnonymous;
  final String? linkError;
  final String? reloadError;
  bool deleted = false;

  // An upgraded guest has none of these on the user itself.
  @override
  String? get displayName => null;
  @override
  String? get email => null;
  @override
  String? get photoURL => null;
  @override
  List<UserInfo> get providerData => isAnonymous ? const [] : [_Info()];

  @override
  Future<UserCredential> linkWithCredential(AuthCredential credential) async {
    if (linkError case final code?) throw FirebaseAuthException(code: code);
    return _Result(_User(uid));
  }

  @override
  Future<void> reload() async {
    if (reloadError case final code?) throw FirebaseAuthException(code: code);
  }

  @override
  Future<void> delete() async => deleted = true;
}

class _Result extends Fake implements UserCredential {
  _Result(this.user);
  @override
  final User? user;
}

class _Firebase extends Fake implements FirebaseAuth {
  _Firebase(this.currentUser, {this.signInError});
  @override
  final User? currentUser;
  final String? signInError;

  @override
  Future<UserCredential> signInWithCredential(AuthCredential credential) async {
    if (signInError case final code?) throw FirebaseAuthException(code: code);
    return _Result(_User('existing'));
  }
}

void main() {
  final discarded = <String>[];
  final google = _Google();
  setUp(() {
    discarded.clear();
    google.token = 'token';
  });
  FirebaseAuthRepository on(User? user, {String? signInError}) =>
      FirebaseAuthRepository(_Firebase(user, signInError: signInError), google, discardGuest: (uid) async => discarded.add(uid));

  test('a guest keeps their account number, and gets the name from Google', () async {
    final account = await on(_User('guest', isAnonymous: true)).signInWithGoogle();
    expect(account,
        const Account(uid: 'guest', name: 'Asha Raman', email: 'asha@example.com', photoUrl: 'https://example.com/a.jpg'));
    expect(discarded, isEmpty);
  });

  test('a guest whose Google account is known goes back to it, and leaves nothing behind', () async {
    final guest = _User('guest', isAnonymous: true, linkError: 'credential-already-in-use');
    final account = await on(guest).signInWithGoogle();
    expect(account?.uid, 'existing');
    expect(discarded, ['guest']);
    expect(guest.deleted, isTrue);
  });

  test('a guest is nobody until they sign in', () {
    expect(on(_User('guest', isAnonymous: true)).current, isNull);
    expect(on(null).current, isNull);
    expect(on(_User('asha')).current?.uid, 'asha');
  });

  test('closing the sheet is not a failure', () async {
    google.token = null;
    expect(await on(null).signInWithGoogle(), isNull);
  });

  test('each failure is explained', () async {
    for (final (code, failure) in [
      ('network-request-failed', SignInFailure.offline),
      ('user-disabled', SignInFailure.blocked),
      ('operation-not-allowed', SignInFailure.unavailable),
      ('internal-error', SignInFailure.failed),
    ]) {
      await expectLater(on(null, signInError: code).signInWithGoogle(), throwsA(failure), reason: code);
    }
  });

  test('only the server\'s own word ends a session', () async {
    for (final (code, end) in [
      ('user-disabled', SessionEnd.closed),
      ('user-not-found', SessionEnd.closed),
      ('user-token-expired', SessionEnd.expired),
      ('invalid-user-token', SessionEnd.expired),
      ('network-request-failed', null),
      ('too-many-requests', null),
    ]) {
      expect(await on(_User('asha', reloadError: code)).check(), end, reason: code);
    }
    expect(await on(_User('asha')).check(), isNull);
  });
}
