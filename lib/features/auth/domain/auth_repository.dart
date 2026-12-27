import 'account.dart';

/// Why someone who was signed in no longer is.
enum SessionEnd {
  /// The sign-in was withdrawn, for example after a password change.
  expired,

  /// The account was blocked or deleted.
  closed,
}

/// Something that stopped a sign-in, in words for the user.
class SignInFailure implements Exception {
  const SignInFailure(this.message);
  final String message;

  static const offline = SignInFailure('You seem to be offline. Check your connection and try again.');
  static const unavailable = SignInFailure('Google sign-in is not available on this phone right now.');
  static const blocked = SignInFailure('This account cannot use FlowAtlas.');
  static const failed = SignInFailure('Sign-in did not work. Please try again.');

  @override
  String toString() => message;
}

/// The citizen's own session. Google is the way to sign in; an anonymous
/// session is used only for guests.
abstract interface class AuthRepository {
  /// False when Firebase could not start, so nobody can sign in.
  bool get available;

  /// The Google account signed in on this phone, restored from last time.
  /// Null for guests.
  Account? get current;

  /// The account whenever it changes from outside the app, null once the
  /// session has ended.
  Stream<Account?> get changes;

  /// Asks the person to choose a Google account. Null if they changed their
  /// mind. Throws [SignInFailure].
  ///
  /// A guest keeps their account number, and with it their backup, unless the
  /// Google account has already been used with FlowAtlas.
  Future<Account?> signInWithGoogle();

  /// The number of a guest's temporary session, starting one if needed.
  Future<String> guestSession();

  /// Asks the server whether the session still stands. Null when it does, or
  /// when the server could not be asked.
  Future<SessionEnd?> check();

  Future<void> signOut();

  /// Confirms with Google that this is still the same person, which Firebase
  /// wants before an account is deleted. False if they changed their mind.
  Future<bool> confirmIdentity();

  /// Deletes the account itself. Call [confirmIdentity] first.
  Future<void> deleteAccount();
}
