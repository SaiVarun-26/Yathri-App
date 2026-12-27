import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/welcome_screen.dart';
import 'features/auth/providers/auth_providers.dart';
import 'features/home/presentation/home_shell.dart';
import 'features/home/providers/app_bootstrap_provider.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'features/settings/providers/settings_providers.dart';

class FlowAtlasApp extends ConsumerWidget {
  const FlowAtlasApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Null while the last session is being restored, which takes a moment.
    final account = ref.watch(accountProvider.select((s) => s.isLoading && !s.hasValue ? null : (signedIn: s.value?.account != null)));
    final ready = ref.watch(settingsProvider.select((s) => s.isLoading ? null : s.value?.onboardingDone ?? false));
    // Kick off the startup pipeline; screens render immediately regardless.
    ref.watch(appBootstrapProvider);
    ref.watch(profileConsentProvider);

    return MaterialApp(
      title: 'FlowAtlas',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) => _Orientation(child: child ?? const SizedBox.shrink()),
      home: AnimatedSwitcher(
        duration: Motion.normal,
        child: switch ((account, ready)) {
          (null, _) || (_, null) => const Scaffold(key: ValueKey('starting')),
          ((signedIn: false), _) => const WelcomeScreen(key: ValueKey('welcome')),
          (_, false) => const OnboardingScreen(key: ValueKey('setup')),
          _ => const HomeShell(key: ValueKey('home')),
        },
      ),
    );
  }
}

/// Phones stay upright; tablets and unfolded foldables may turn. Follows the
/// screen, so unfolding a device takes effect at once.
class _Orientation extends StatefulWidget {
  const _Orientation({required this.child});
  final Widget child;

  @override
  State<_Orientation> createState() => _OrientationState();
}

class _OrientationState extends State<_Orientation> {
  bool? _large;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    if (size.isEmpty) return; // not laid out yet
    final large = size.shortestSide >= 600;
    if (large == _large) return;
    _large = large;
    SystemChrome.setPreferredOrientations(large ? const [] : const [DeviceOrientation.portraitUp]);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
