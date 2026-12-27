import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'portal_message.dart';
import 'portal_theme.dart';

/// Email and password sign-in. It knows no accounts and no regions: Firebase
/// decides who gets in, and the account's claims decide what opens.
class SignInPage extends StatefulWidget {
  const SignInPage({super.key, required this.auth});
  final FirebaseAuth auth;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// The same words for a wrong password and an unknown address, so the page
  /// does not reveal who has an account.
  static String _explain(String code) => switch (code) {
        'invalid-email' => 'That email address is not valid.',
        'user-disabled' => 'This account has been disabled.',
        'too-many-requests' => 'Too many attempts. Wait a few minutes and try again.',
        'network-request-failed' => 'No connection. Check your internet and try again.',
        'operation-not-allowed' => 'Email sign-in is switched off for this project.',
        _ => 'Email or password is incorrect.',
      };

  Future<void> _signIn() async {
    final email = _email.text.trim();
    if (email.isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.signInWithEmailAndPassword(email: email, password: _password.text);
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _explain(e.code));
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not sign in. Please try again.');
    } finally {
      if (mounted) {
        _password.clear();
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return PortalMessage(
      title: 'Sign in',
      actions: [FilledButton(onPressed: _busy ? null : _signIn, child: Text(_busy ? 'Signing in…' : 'Sign in'))],
      children: [
        const SizedBox(height: Gap.x3),
        AutofillGroup(
          child: Column(children: [
            TextField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
            ),
            const SizedBox(height: Gap.x2),
            TextField(
              controller: _password,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _busy ? null : _signIn(),
            ),
          ]),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: Gap.x2),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
      ],
    );
  }
}
