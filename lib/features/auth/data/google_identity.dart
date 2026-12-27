import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import '../domain/auth_repository.dart';

/// Android's own "choose an account" sheet.
class GoogleIdentity {
  Future<void>? _ready;

  /// The web client id comes from google-services.json.
  Future<void> _start() => _ready ??= GoogleSignInPlatform.instance.init(const InitParameters());

  /// Proof from Google of who the person is, for Firebase. Null if they closed
  /// the sheet. Throws [SignInFailure].
  Future<String?> idToken() async {
    try {
      await _start();
      final result = await GoogleSignInPlatform.instance.authenticate(const AuthenticateParameters());
      return result.authenticationTokens.idToken ?? (throw SignInFailure.failed);
    } on GoogleSignInException catch (e) {
      switch (e.code) {
        case GoogleSignInExceptionCode.canceled || GoogleSignInExceptionCode.interrupted:
          return null;
        case GoogleSignInExceptionCode.clientConfigurationError || GoogleSignInExceptionCode.providerConfigurationError:
          throw SignInFailure.unavailable;
        default:
          throw SignInFailure.failed;
      }
    }
  }

  /// Forgets the choice, so the next sign-in asks which account again.
  Future<void> signOut() async {
    try {
      await _start();
      await GoogleSignInPlatform.instance.signOut(const SignOutParams());
    } catch (_) {
      // Only a convenience: the Firebase session is what counts.
    }
  }
}
