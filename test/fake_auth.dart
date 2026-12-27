import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

/// An account as an administrator set it up. Change [claims] as the account
/// tool would; the portal learns of it when the token is renewed.
class FakeAccount extends Fake implements User {
  FakeAccount(this.email, {this.password = 'right', this.displayName, this.claims = const {}, this.isAnonymous = false});

  @override
  final String email;
  @override
  final String? displayName;
  @override
  final bool isAnonymous;
  final String password;
  Map<String, dynamic> claims;

  /// Thrown when the token is asked for, if set.
  Object? failure;

  @override
  String get uid => 'uid-$email';

  @override
  Future<IdTokenResult> getIdTokenResult([bool forceRefresh = false]) async {
    if (failure case final f?) throw f;
    return _Token({...claims});
  }
}

class _Token extends Fake implements IdTokenResult {
  _Token(this.claims);
  @override
  final Map<String, dynamic> claims;
}

class _Credential extends Fake implements UserCredential {}

/// Enough of Firebase Authentication to sign in and out for real accounts.
class FakeAuth extends Fake implements FirebaseAuth {
  FakeAuth(List<FakeAccount> accounts) : _accounts = {for (final a in accounts) a.email: a};
  final Map<String, FakeAccount> _accounts;
  final _sessions = StreamController<User?>.broadcast();
  final _tokens = StreamController<User?>.broadcast();

  @override
  User? currentUser;

  Stream<User?> _from(StreamController<User?> changes) {
    late final StreamController<User?> out;
    StreamSubscription<User?>? sub;
    out = StreamController(
      onListen: () {
        out.add(currentUser);
        sub = changes.stream.listen(out.add);
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  @override
  Stream<User?> authStateChanges() => _from(_sessions);

  @override
  Stream<User?> idTokenChanges() => _from(_tokens);

  void enter(FakeAccount? account) {
    currentUser = account;
    _sessions.add(account);
    _tokens.add(account);
  }

  /// Firebase renews the token by itself, about every hour.
  void renew() => _tokens.add(currentUser);

  @override
  Future<UserCredential> signInWithEmailAndPassword({required String email, required String password}) async {
    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(email)) throw FirebaseAuthException(code: 'invalid-email');
    final account = _accounts[email];
    if (account == null) throw FirebaseAuthException(code: 'user-not-found');
    if (account.password != password) throw FirebaseAuthException(code: 'wrong-password');
    enter(account);
    return _Credential();
  }

  @override
  Future<void> signOut() async => enter(null);
}
