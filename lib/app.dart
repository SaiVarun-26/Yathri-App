import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'features/home/presentation/home_shell.dart';
import 'features/home/providers/app_bootstrap_provider.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'features/settings/providers/settings_providers.dart';

class FlowAtlasApp extends ConsumerWidget {
  const FlowAtlasApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    // Kick off the startup pipeline; screens render immediately regardless.
    ref.watch(appBootstrapProvider);

    return MaterialApp(
      title: 'FlowAtlas',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) => _Orientation(child: child ?? const SizedBox.shrink()),
      home: settings.when(
        loading: () => const Scaffold(body: SizedBox.shrink()),
        error: (_, _) => const OnboardingScreen(),
        data: (s) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: s.onboardingDone ? const HomeShell(key: ValueKey('home')) : const OnboardingScreen(key: ValueKey('onboarding')),
        ),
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
