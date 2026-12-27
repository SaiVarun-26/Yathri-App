import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../domain/account.dart';
import '../domain/auth_repository.dart';

/// Used when Firebase cannot start, and for guests who are offline the first
/// time. Only a random number on this phone.
class LocalAuthRepository implements AuthRepository {
  static const _key = 'local_user_id';

  @override
  bool get available => false;

  @override
  Account? get current => null;

  @override
  Stream<Account?> get changes => const Stream.empty();

  @override
  Future<Account?> signInWithGoogle() async => throw SignInFailure.unavailable;

  @override
  Future<String> guestSession() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_key);
    if (existing != null) return existing;
    final id = 'local-${const Uuid().v4()}';
    await prefs.setString(_key, id);
    return id;
  }

  @override
  Future<SessionEnd?> check() async => null;

  @override
  Future<void> signOut() async {}

  @override
  Future<bool> confirmIdentity() async => true;

  @override
  Future<void> deleteAccount() async {}
}
