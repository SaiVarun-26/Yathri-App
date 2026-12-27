import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/firebase/anonymous_link.dart';
import '../../settings/providers/settings_providers.dart';
import '../../transparency/providers/transparency_providers.dart';
import '../../trips/providers/tracking_providers.dart';
import '../data/firebase_auth_repository.dart';
import '../data/google_identity.dart';
import '../data/local_auth_repository.dart';
import '../data/profile_repository.dart';
import '../domain/account.dart';
import '../domain/auth_repository.dart';
import '../domain/user_profile.dart';

/// Overridden in `main()` once Firebase initialisation has been attempted.
final firebaseAvailableProvider = Provider<bool>((ref) => false);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final profiles = ref.watch(profileRepositoryProvider);
  if (profiles == null) return LocalAuthRepository();
  return FirebaseAuthRepository(FirebaseAuth.instance, GoogleIdentity(), discardGuest: profiles.deleteEverything);
});

final profileRepositoryProvider = Provider<ProfileRepository?>(
  (ref) => ref.watch(firebaseAvailableProvider) ? ProfileRepository(FirebaseDatabase.instance) : null,
);

/// Who is using the app. Nobody, until they sign in or choose to carry on as a
/// guest.
@immutable
class AccountState {
  const AccountState({this.account, this.ended});
  final Account? account;

  /// Set when the last session ended by itself, so the welcome screen can say
  /// why the person has to sign in again.
  final SessionEnd? ended;
}

enum SignInOutcome { signedIn, cancelled }

class AccountNotifier extends AsyncNotifier<AccountState> {
  static const _guestKey = 'guest';

  /// The account signed in on this phone. Still there when Firebase no longer
  /// has a session means that it ended.
  static const _sessionKey = 'signed_in_uid';

  /// The account whose trips are on this phone, kept after signing out.
  static const _ownerKey = 'data_owner_uid';
  static const _profileKey = 'profile_saved_uid';

  /// A country chosen before there was a profile to put it in.
  static const _countryKey = 'chosen_country';

  /// True while the app itself is changing the session, so that the change is
  /// not taken for one from outside.
  bool _changing = false;
  DateTime? _checkedAt;

  AuthRepository get _auth => ref.read(authRepositoryProvider);

  @override
  Future<AccountState> build() async {
    final auth = ref.watch(authRepositoryProvider);
    final prefs = await SharedPreferences.getInstance();
    final changes = auth.changes.listen(_onChange, onError: (Object e) => debugPrint('Session: $e'));
    ref.onDispose(changes.cancel);

    final account = auth.current;
    if (account != null) {
      unawaited(Future(checkSession));
      if (prefs.getString(_profileKey) != account.uid) unawaited(Future(() => _recordProfile(account)));
      return AccountState(account: account);
    }
    if (prefs.getBool(_guestKey) ?? false) return const AccountState(account: Account.guest());
    final lost = auth.available && prefs.getString(_sessionKey) != null;
    return AccountState(ended: lost ? SessionEnd.expired : null);
  }

  void _onChange(Account? account) {
    final known = state.value?.account;
    if (_changing || known == null || known.isGuest) return;
    if (account == null) {
      _end(SessionEnd.expired);
    } else if (account != known) {
      state = AsyncData(AccountState(account: account));
    }
  }

  void _end(SessionEnd why) => state = AsyncData(AccountState(ended: why));

  /// Asks the server whether the session still stands, at most once an hour.
  /// Being offline changes nothing.
  Future<void> checkSession() async {
    final account = state.value?.account;
    final now = DateTime.now();
    final last = _checkedAt;
    if (account == null || account.isGuest || (last != null && now.difference(last) < const Duration(hours: 1))) return;
    _checkedAt = now;
    final ended = await _auth.check();
    if (ended == null || state.value?.account != account) return;
    await _change(() async {
      await _auth.signOut();
      _end(ended);
    });
  }

  Future<T> _change<T>(Future<T> Function() action) async {
    _changing = true;
    try {
      return await action();
    } finally {
      _changing = false;
    }
  }

  /// Signs in with Google. When the phone holds someone else's trips,
  /// [mayReplace] is asked before they are removed. Throws [SignInFailure].
  Future<SignInOutcome> signIn({required Future<bool> Function() mayReplace}) => _change(() async {
        final account = await _auth.signInWithGoogle();
        if (account == null) return SignInOutcome.cancelled;

        final prefs = await SharedPreferences.getInstance();
        final owner = prefs.getString(_ownerKey);
        if (owner != null && owner != account.uid) {
          if (!await mayReplace()) {
            await _auth.signOut();
            state = const AsyncData(AccountState());
            return SignInOutcome.cancelled;
          }
          // Nobody is signed in as far as the rest of the app knows, so this
          // only touches the phone.
          await ref.read(personalDataProvider).eraseAll();
        }
        await prefs.setString(_ownerKey, account.uid);
        await prefs.setString(_sessionKey, account.uid);
        await prefs.remove(_guestKey);
        _checkedAt = DateTime.now();
        state = AsyncData(AccountState(account: account));
        unawaited(_recordProfile(account));
        return SignInOutcome.signedIn;
      });

  /// Carries on without an account. Trips stay on the phone, with a backup
  /// under a random number.
  Future<void> continueAsGuest() async {
    await (await SharedPreferences.getInstance()).setBool(_guestKey, true);
    state = const AsyncData(AccountState(account: Account.guest()));
  }

  /// Trips stay on the phone for when the same person comes back.
  Future<void> signOut() => _change(() async {
        await ref.read(trackingProvider.notifier).suspend();
        await _auth.signOut();
        await _forgetSession();
        state = const AsyncData(AccountState());
      });

  /// Deletes the account and everything kept for it, here and in the cloud.
  /// False if the person changed their mind. Throws when it could not be done.
  Future<bool> deleteAccount() => _change(() async {
        final account = state.value?.account;
        if (account == null || account.isGuest || !await _auth.confirmIdentity()) return false;
        await ref.read(profileRepositoryProvider)?.deleteEverything(account.uid);
        await ref.read(trackingProvider.notifier).suspend();
        await ref.read(personalDataProvider).eraseAll();
        await ref.read(settingsProvider.notifier).reset();
        if (ref.read(firebaseAvailableProvider)) await AnonymousLink.forget();
        await _auth.deleteAccount();
        await _forgetSession();
        await (await SharedPreferences.getInstance()).remove(_ownerKey);
        state = const AsyncData(AccountState());
        return true;
      });

  /// Changes the country in the profile, or keeps it for when there is one.
  Future<void> setCountry(String country) async {
    final account = state.value?.account;
    if (account == null || account.isGuest) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_profileKey) != account.uid) {
      await prefs.setString(_countryKey, country);
      return;
    }
    await ref.read(profileRepositoryProvider)?.setCountry(account.uid, country);
    if (ref.mounted) ref.invalidate(userProfileProvider);
  }

  Future<void> _forgetSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_guestKey);
    await prefs.remove(_sessionKey);
    await prefs.remove(_profileKey);
    await prefs.remove(_countryKey);
  }

  /// Creates or updates the profile. Tried again at the next launch when it
  /// does not work now; signing in never waits for it.
  Future<void> _recordProfile(Account account) async {
    final profiles = ref.read(profileRepositoryProvider);
    if (profiles == null) return;
    for (final wait in const [0, 2, 6]) {
      // The database learns of a new sign-in a moment after the app does.
      await Future<void>.delayed(Duration(seconds: wait));
      if (!ref.mounted || state.value?.account?.uid != account.uid) return;
      try {
        final settings = await ref.read(settingsProvider.future);
        final prefs = await SharedPreferences.getInstance();
        final country = prefs.getString(_countryKey);
        await profiles.recordSignIn(account, country: country, consent: settings.shareAnonymously);
        await prefs.setString(_profileKey, account.uid);
        // Chosen while that was on its way.
        final chosen = prefs.getString(_countryKey);
        if (chosen != null && chosen != country) await profiles.setCountry(account.uid, chosen);
        await prefs.remove(_countryKey);
        if (ref.mounted) ref.invalidate(userProfileProvider);
        return;
      } catch (e) {
        debugPrint('Profile not saved yet: $e');
      }
    }
  }
}

final accountProvider = AsyncNotifierProvider<AccountNotifier, AccountState>(AccountNotifier.new);

/// The signed-in person or guest, null when there is neither.
final currentAccountProvider = Provider<Account?>((ref) => ref.watch(accountProvider.select((s) => s.value?.account)));

/// What is stored about the signed-in person, read back from the server.
final userProfileProvider = FutureProvider.autoDispose<UserProfile?>((ref) async {
  final account = ref.watch(currentAccountProvider);
  final profiles = ref.watch(profileRepositoryProvider);
  if (account == null || account.isGuest || profiles == null) return null;
  return profiles.load(account.uid);
});

/// Keeps the profile's copy of the sharing choice in step with the phone's.
/// Watched from the root of the app, because the choice is first made before
/// there is a home page.
final profileConsentProvider = Provider<void>((ref) {
  final account = ref.watch(currentAccountProvider);
  final profiles = ref.watch(profileRepositoryProvider);
  if (account == null || account.isGuest || profiles == null) return;
  ref.listen(settingsProvider.select((s) => s.value?.shareAnonymously), (before, now) {
    if (before == null || now == null || before == now) return;
    unawaited(profiles.setConsent(account.uid, now).catchError((Object e) => debugPrint('Consent copy: $e')));
  });
});

class AuthSession {
  const AuthSession({required this.uid, required this.cloud});

  /// Nobody is signed in.
  static const none = AuthSession(uid: '', cloud: false);

  final String uid;

  /// True when [uid] is a Firebase uid and cloud features can be used.
  final bool cloud;

  String? get cloudUid => cloud ? uid : null;
}

/// The session behind the private backup: the Google account's or, for a
/// guest, a temporary anonymous one. A guest who is offline the first time
/// carries on locally, and the app tries again later.
final authSessionProvider = FutureProvider<AuthSession>((ref) async {
  await ref.watch(accountProvider.selectAsync((s) => s.account));
  final account = ref.watch(currentAccountProvider);
  if (account == null) return AuthSession.none;
  if (!account.isGuest) return AuthSession(uid: account.uid, cloud: true);
  final auth = ref.watch(authRepositoryProvider);
  try {
    return AuthSession(uid: await auth.guestSession().timeout(const Duration(seconds: 8)), cloud: auth.available);
  } catch (_) {
    return AuthSession(uid: await LocalAuthRepository().guestSession(), cloud: false);
  }
});
