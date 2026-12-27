import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/firebase/firebase_bootstrap.dart';
import 'features/government/data/region_loader.dart';
import 'features/government/domain/data_source.dart';
import 'features/government/domain/portal_access.dart';
import 'features/government/domain/region.dart';
import 'features/government/domain/region_config.dart';
import 'features/government/presentation/admin_dashboard.dart';
import 'features/government/presentation/portal_theme.dart';
import 'features/government/providers/admin_providers.dart';
import 'features/government/regions/regions.dart';

/// Separate Government portal entry point.
///
///   flutter run -t lib/admin_main.dart -d chrome
///
/// It is not referenced by the citizen app (`lib/main.dart`), so none of its
/// code ships in the citizen build.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(_Portal(firebaseReady: await FirebaseBootstrap.init(keepOffline: false)));
}

class _Portal extends StatefulWidget {
  const _Portal({required this.firebaseReady});
  final bool firebaseReady;

  @override
  State<_Portal> createState() => _PortalState();
}

class _PortalState extends State<_Portal> {
  /// Sample data can be explored without an account. A signed-in officer
  /// switches to it in the dashboard instead.
  bool _choosing = false;
  RegionConfig? _sample;

  void _chooseSample() => setState(() {
        // One client needs no choice.
        if (Regions.all.length == 1) {
          _sample = Regions.all.single;
        } else {
          _choosing = true;
        }
      });

  void _leaveSample() => setState(() {
        _choosing = false;
        _sample = null;
      });

  @override
  Widget build(BuildContext context) {
    final sample = _sample;
    return MaterialApp(
      title: 'Yathri Government Portal',
      debugShowCheckedModeBanner: false,
      theme: PortalTheme.data,
      home: sample != null
          ? _RegionDashboard(config: sample, sample: true, onLeave: _leaveSample)
          : _choosing
              ? _SampleChoice(onChosen: (r) => setState(() => _sample = r), onBack: _leaveSample)
              : widget.firebaseReady
                  ? _AccountGate(onSample: _chooseSample)
                  : _NotConnected(onSample: _chooseSample),
    );
  }
}

/// Shows the right screen for the current account. Data access itself is
/// enforced by the database rules (custom claims), not by this widget.
class _AccountGate extends StatelessWidget {
  const _AccountGate({required this.onSample});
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

/// Reads the account's claims and opens the one region they name. The region
/// is never a choice, and follows the claims if they change while the portal
/// is open.
class _AccessCheck extends StatefulWidget {
  const _AccessCheck({super.key, required this.user});
  final User user;

  @override
  State<_AccessCheck> createState() => _AccessCheckState();
}

class _AccessCheckState extends State<_AccessCheck> {
  StreamSubscription<User?>? _tokens;
  PortalAccess? _access;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _check(refresh: true);
    // Firebase renews the token every hour, with the claims as they are then.
    // Until the first check is done, only an older token could arrive here.
    _tokens = FirebaseAuth.instance.idTokenChanges().listen((user) {
      if (user?.uid == widget.user.uid && _access != null) _check(refresh: false);
    });
  }

  @override
  void dispose() {
    _tokens?.cancel();
    super.dispose();
  }

  /// [refresh] forces a new token, so access granted a moment ago is picked up.
  Future<void> _check({required bool refresh}) async {
    try {
      final token = await widget.user.getIdTokenResult(refresh);
      if (mounted) {
        setState(() {
          _access = PortalAccess.of(token.claims);
          _failed = false;
        });
      }
    } catch (_) {
      // An open dashboard keeps its region until the claims can be read again.
      if (mounted) setState(() => _failed = _access == null);
    }
  }

  void _retry() {
    setState(() {
      _access = null;
      _failed = false;
    });
    _check(refresh: true);
  }

  @override
  Widget build(BuildContext context) {
    void signOut() => FirebaseAuth.instance.signOut();
    final access = _access;
    final region = access?.region;
    if (region != null) {
      return _RegionDashboard(
        key: ValueKey(region.id),
        config: region,
        account: widget.user.email,
        onLeave: signOut,
      );
    }
    if (access == null && !_failed) return const _Checking();
    final email = widget.user.email ?? 'This account';
    final place = access?.place;
    return _Message(
      title: _failed
          ? 'Could not check your access'
          : place == null
              ? 'No access to this portal'
              : 'No dashboard for this region',
      message: _failed
          ? 'The sign-in service could not be reached. Check your connection and try again.'
          : place == null
              ? '$email is signed in but is not a government account with a region. '
                  'Ask the portal administrator to add it.'
              : '$email belongs to $place, which has not been set up here yet. Ask the portal administrator.',
      actions: [
        FilledButton(onPressed: _retry, child: const Text('Check again')),
        OutlinedButton(onPressed: signOut, child: const Text('Sign out')),
      ],
    );
  }
}

/// Loads one region's geography, then opens the shared dashboard on it.
class _RegionDashboard extends StatefulWidget {
  const _RegionDashboard({
    super.key,
    required this.config,
    required this.onLeave,
    this.account,
    this.sample = false,
  });

  final RegionConfig config;
  final String? account;

  /// Nobody is signed in, so there is only sample data to see.
  final bool sample;
  final VoidCallback onLeave;

  @override
  State<_RegionDashboard> createState() => _RegionDashboardState();
}

class _RegionDashboardState extends State<_RegionDashboard> {
  late Future<Region> _region = RegionLoader.load(widget.config);

  @override
  Widget build(BuildContext context) => FutureBuilder<Region>(
        future: _region,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const _Checking();
          final region = snap.data;
          if (region == null) {
            return _Message(
              title: 'Could not load the map of ${widget.config.name}',
              message: 'Check your connection and try again.',
              actions: [
                FilledButton(
                  onPressed: () => setState(() {
                    _region = RegionLoader.load(widget.config);
                  }),
                  child: const Text('Try again'),
                ),
                OutlinedButton(onPressed: widget.onLeave, child: Text(widget.sample ? 'Back' : 'Sign out')),
              ],
            );
          }
          // Everything the dashboard holds lives in this scope, so nothing
          // from one account or region can reach another.
          return ProviderScope(
            overrides: [
              regionProvider.overrideWithValue(region),
              startSourceProvider.overrideWithValue(widget.sample ? DataSource.sample : DataSource.initial),
            ],
            child: AdminDashboard(account: widget.account, onLeave: widget.onLeave, signedIn: !widget.sample),
          );
        },
      );
}

/// Signed-in accounts never see this: their region comes with the account.
class _SampleChoice extends StatelessWidget {
  const _SampleChoice({required this.onChosen, required this.onBack});
  final ValueChanged<RegionConfig> onChosen;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => _Message(
        title: 'Explore with sample data',
        message: 'Made-up trips, to see how the portal looks for each government.',
        actions: [
          for (final r in Regions.all) OutlinedButton(onPressed: () => onChosen(r), child: Text(r.name)),
          TextButton(onPressed: onBack, child: const Text('Back')),
        ],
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
