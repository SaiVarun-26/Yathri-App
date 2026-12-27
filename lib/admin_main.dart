import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'core/firebase/firebase_bootstrap.dart';
import 'features/government/presentation/portal_gate.dart';
import 'features/government/presentation/portal_message.dart';
import 'features/government/presentation/portal_theme.dart';

/// Separate Government portal entry point.
///
///   flutter run -t lib/admin_main.dart -d chrome
///
/// It is not referenced by the citizen app (`lib/main.dart`), so none of its
/// code ships in the citizen build.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final connected = await FirebaseBootstrap.init(keepOffline: false);
  runApp(MaterialApp(
    title: 'FlowAtlas Government Portal',
    debugShowCheckedModeBanner: false,
    theme: PortalTheme.data,
    home: connected
        ? PortalGate(auth: FirebaseAuth.instance, database: () => FirebaseDatabase.instance)
        : const PortalMessage(
            title: 'The portal is not connected',
            message: 'This build has no Firebase configuration for the platform it is running on, so nobody can sign '
                'in. Run "flutterfire configure" with this platform selected, then build again.',
          ),
  ));
}
