import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/region_loader.dart';
import '../domain/officer.dart';
import '../domain/region.dart';
import '../domain/region_config.dart';
import '../providers/admin_providers.dart';
import 'admin_dashboard.dart';
import 'portal_message.dart';
import 'sign_in_page.dart';

/// Sign in, then the profile Firebase holds for the account, then the
/// dashboard of its region. There is no other way in.
///
/// What an account can read is decided by the database rules, from the same
/// claims. This only keeps the screen in step with them.
class PortalGate extends StatefulWidget {
  const PortalGate({super.key, required this.auth, required this.database});
  final FirebaseAuth auth;

  /// Only called once live data is opened.
  final FirebaseDatabase Function() database;

  @override
  State<PortalGate> createState() => _PortalGateState();
}

class _PortalGateState extends State<PortalGate> {
  StreamSubscription<User?>? _accounts;
  User? _user;
  bool _ready = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _accounts = widget.auth.authStateChanges().listen((user) {
      if (!mounted) return;
      // Closes anything still open over a dashboard that is going away, such
      // as when the officer signed out in another tab.
      if (user?.uid != _user?.uid) Navigator.of(context).popUntil((route) => route.isFirst);
      setState(() {
        // Citizens' phones sign in anonymously. That is no way into the portal.
        _user = user == null || user.isAnonymous ? null : user;
        _ready = true;
        _leaving = false;
      });
    });
  }

  @override
  void dispose() {
    _accounts?.cancel();
    super.dispose();
  }

  /// Takes the dashboard down first. With it go its listeners, its providers
  /// and every trip in memory, while the account may still close them. Then
  /// ends the session, which also forgets the saved sign-in.
  Future<void> _signOut() async {
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => _leaving = true);
    await WidgetsBinding.instance.endOfFrame;
    RegionLoader.forget();
    try {
      await widget.auth.signOut();
    } catch (_) {
      if (mounted) setState(() => _leaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (!_ready || _leaving) return const PortalLoading();
    if (user == null) return SignInPage(auth: widget.auth);
    return _AccessCheck(
      key: ValueKey(user.uid),
      auth: widget.auth,
      database: widget.database,
      user: user,
      onSignOut: _signOut,
    );
  }
}

/// Reads the account's claims and opens the one region they name. The region
/// is never a choice, and follows the claims if they change while the portal
/// is open.
class _AccessCheck extends StatefulWidget {
  const _AccessCheck({
    super.key,
    required this.auth,
    required this.database,
    required this.user,
    required this.onSignOut,
  });

  final FirebaseAuth auth;
  final FirebaseDatabase Function() database;
  final User user;
  final VoidCallback onSignOut;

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
    _tokens = widget.auth.idTokenChanges().listen((user) {
      if (user?.uid == widget.user.uid && _access != null) _check(refresh: false);
    });
  }

  @override
  void dispose() {
    _tokens?.cancel();
    super.dispose();
  }

  /// [refresh] fetches a new token from Firebase instead of using a saved one,
  /// so access given or taken a moment ago counts.
  Future<void> _check({required bool refresh}) async {
    try {
      final token = await widget.user.getIdTokenResult(refresh);
      if (mounted) {
        setState(() {
          _access = PortalAccess.of(token.claims, name: widget.user.displayName, email: widget.user.email);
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
    final email = widget.user.email ?? 'This account';
    final (title, message) = switch (_access) {
      Granted() => (null, null),
      null when !_failed => (null, null),
      null => (
          'Could not check your access',
          'The sign-in service could not be reached. Check your connection and try again.',
        ),
      NotGovernment() => (
          'No access to this portal',
          '$email is signed in but is not a government account with a region. Ask the portal administrator to add it.',
        ),
      NotPermitted(:final officer) => (
          'No permission to open the dashboard',
          '$email belongs to ${officer.government} but may not open its dashboard. Ask the portal administrator.',
        ),
      NotSetUp(:final officer) => (
          'No dashboard for this region',
          '$email belongs to ${officer.place}, which has not been set up here yet. Ask the portal administrator.',
        ),
    };
    if (title != null) {
      return PortalMessage(title: title, message: message, actions: [
        FilledButton(onPressed: _retry, child: const Text('Check again')),
        OutlinedButton(onPressed: widget.onSignOut, child: const Text('Sign out')),
      ]);
    }
    return switch (_access) {
      Granted(:final officer, :final region) => _RegionDashboard(
          key: ValueKey(region.id),
          officer: officer,
          config: region,
          auth: widget.auth,
          database: widget.database,
          onSignOut: widget.onSignOut,
        ),
      _ => const PortalLoading(),
    };
  }
}

/// Loads one region's geography, then opens the shared dashboard on it.
class _RegionDashboard extends StatefulWidget {
  const _RegionDashboard({
    super.key,
    required this.officer,
    required this.config,
    required this.auth,
    required this.database,
    required this.onSignOut,
  });

  final Officer officer;
  final RegionConfig config;
  final FirebaseAuth auth;
  final FirebaseDatabase Function() database;
  final VoidCallback onSignOut;

  @override
  State<_RegionDashboard> createState() => _RegionDashboardState();
}

class _RegionDashboardState extends State<_RegionDashboard> {
  late Future<Region> _region = RegionLoader.load(widget.config);

  /// Scroll positions, which are not for the next officer either.
  final _pages = PageStorageBucket();

  @override
  Widget build(BuildContext context) => FutureBuilder<Region>(
        future: _region,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const PortalLoading();
          final region = snap.data;
          if (region == null) {
            return PortalMessage(
              title: 'Could not load the map of ${widget.config.name}',
              message: 'Check your connection and try again.',
              actions: [
                FilledButton(
                  onPressed: () => setState(() {
                    _region = RegionLoader.load(widget.config);
                  }),
                  child: const Text('Try again'),
                ),
                OutlinedButton(onPressed: widget.onSignOut, child: const Text('Sign out')),
              ],
            );
          }
          // Everything the dashboard holds lives in this scope, so nothing
          // from one account or region can reach another.
          return ProviderScope(
            overrides: [
              officerProvider.overrideWithValue(widget.officer),
              regionProvider.overrideWithValue(region),
              portalAuthProvider.overrideWithValue(widget.auth),
              portalDatabaseProvider.overrideWith((ref) => widget.database()),
            ],
            child: PageStorage(bucket: _pages, child: AdminDashboard(onSignOut: widget.onSignOut)),
          );
        },
      );
}
