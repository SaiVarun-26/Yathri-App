import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/firebase/firebase_bootstrap.dart';
import 'features/government/presentation/admin_dashboard.dart';
import 'features/government/presentation/portal_theme.dart';
import 'features/government/providers/admin_providers.dart';

/// Separate Government portal entry point.
///
///   flutter run -t lib/admin_main.dart -d chrome
///
/// It is not referenced by the citizen app (`lib/main.dart`), so none of its
/// code ships in the citizen build.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(_Portal(firebaseReady: await FirebaseBootstrap.init()));
}

class _Portal extends StatefulWidget {
  const _Portal({required this.firebaseReady});
  final bool firebaseReady;

  @override
  State<_Portal> createState() => _PortalState();
}

class _PortalState extends State<_Portal> {
  /// Sample data appears only when someone asks for it, never as a silent
  /// stand-in for a database that is not connected.
  bool _sample = false;

  void _setSample(bool value) => setState(() => _sample = value);

  @override
  Widget build(BuildContext context) => ProviderScope(
        // A new scope each time, so sample and real data can never mix.
        key: ValueKey(_sample),
        overrides: [adminDemoModeProvider.overrideWithValue(_sample)],
        child: MaterialApp(
          title: 'Yathri Government Portal',
          debugShowCheckedModeBanner: false,
          theme: PortalTheme.data,
          home: _sample
              ? AdminDashboard(onLeave: () => _setSample(false))
              : widget.firebaseReady
                  ? _AdminGate(onSample: () => _setSample(true))
                  : _NotConnected(onSample: () => _setSample(true)),
        ),
      );
}

/// Shows the right screen for the current account. Data access itself is
/// enforced by the database rules (admin custom claim), not by this widget.
class _AdminGate extends StatelessWidget {
  const _AdminGate({required this.onSample});
  final VoidCallback onSample;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const _Checking();
        final user = snap.data;
        if (user == null || user.isAnonymous) return _LoginScreen(onSample: onSample);
        return _AccessCheck(key: ValueKey(user.uid), user: user);
      },
    );
  }
}

/// Confirms the signed-in account carries the admin claim.
class _AccessCheck extends StatefulWidget {
  const _AccessCheck({super.key, required this.user});
  final User user;

  @override
  State<_AccessCheck> createState() => _AccessCheckState();
}

class _AccessCheckState extends State<_AccessCheck> {
  late Future<bool> _isAdmin = _check();

  /// Forces a new token, so access granted a moment ago is picked up.
  Future<bool> _check() async {
    final token = await widget.user.getIdTokenResult(true);
    return token.claims?['admin'] == true;
  }

  void _retry() => setState(() {
        _isAdmin = _check();
      });

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: _isAdmin,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const _Checking();
          void signOut() => FirebaseAuth.instance.signOut();
          final email = widget.user.email ?? 'This account';
          if (snap.data == true) return AdminDashboard(account: widget.user.email, onLeave: signOut);
          return _Message(
            title: snap.hasError ? 'Could not check your access' : 'No access to this portal',
            message: snap.hasError
                ? 'The sign-in service could not be reached. Check your connection and try again.'
                : '$email is signed in but has not been given admin access. Ask the portal administrator to add it.',
            actions: [
              FilledButton(onPressed: _retry, child: const Text('Check again')),
              OutlinedButton(onPressed: signOut, child: const Text('Sign out')),
            ],
          );
        },
      );
}

class _Checking extends StatelessWidget {
  const _Checking();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _NotConnected extends StatelessWidget {
  const _NotConnected({required this.onSample});
  final VoidCallback onSample;

  @override
  Widget build(BuildContext context) => _Message(
        title: 'The portal is not connected',
        message: 'This build has no Firebase configuration for the platform it is running on, so no trips can be '
            'loaded. Run "flutterfire configure" with this platform selected, then build again.',
        actions: [OutlinedButton(onPressed: onSample, child: const Text('Explore with sample data'))],
      );
}

/// Centred card used for sign-in and every "cannot continue" state.
class _Message extends StatelessWidget {
  const _Message({required this.title, this.message, this.children = const [], this.actions = const []});
  final String title;
  final String? message;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Yathri Government Portal', style: theme.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(title, style: theme.textTheme.headlineMedium),
                    if (message != null) ...[
                      const SizedBox(height: 10),
                      Text(message!, style: theme.textTheme.bodyMedium),
                    ],
                    ...children,
                    for (final a in actions) ...[const SizedBox(height: 12), a],
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginScreen extends StatefulWidget {
  const _LoginScreen({required this.onSample});
  final VoidCallback onSample;

  @override
  State<_LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<_LoginScreen> {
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
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: _password.text);
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _explain(e.code));
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not sign in. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return _Message(
      title: 'Sign in',
      actions: [
        FilledButton(onPressed: _busy ? null : _signIn, child: Text(_busy ? 'Signing in…' : 'Sign in')),
        TextButton(onPressed: widget.onSample, child: const Text('Explore with sample data')),
      ],
      children: [
        const SizedBox(height: 20),
        AutofillGroup(
          child: Column(children: [
            TextField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
            ),
            const SizedBox(height: 12),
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
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}
