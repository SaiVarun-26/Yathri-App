import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../analytics/presentation/insights_screen.dart';
import '../../auth/providers/auth_providers.dart';
import '../../diary/presentation/diary_screen.dart';
import '../../places/providers/places_providers.dart';
import '../../reminders/providers/commute_providers.dart';
import '../../rewards/presentation/rewards_screen.dart';
import '../../transparency/presentation/privacy_screen.dart';
import '../../transparency/providers/transparency_providers.dart';
import '../../trips/providers/tracking_providers.dart';
import '../../trips/providers/trip_providers.dart';
import 'home_screen.dart';
import 'widgets/lazy_tabs.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  int _index = 0;

  static const _tabs = <Widget>[HomeScreen(), DiaryScreen(), InsightsScreen(), RewardsScreen(), PrivacyScreen()];

  /// Icon, selected icon and label, in the order of [_tabs].
  static const _destinations = <(IconData, IconData, String)>[
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.menu_book_outlined, Icons.menu_book_rounded, 'Diary'),
    (Icons.insights_outlined, Icons.insights_rounded, 'Insights'),
    (Icons.emoji_events_outlined, Icons.emoji_events_rounded, 'Rewards'),
    (Icons.shield_outlined, Icons.shield_rounded, 'Privacy'),
  ];

  late final _scrolls = [for (final _ in _tabs) ScrollController()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Detection carries on after a sign-in, if it was on before.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(trackingProvider.notifier).refreshFromService();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _scrolls) {
      s.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Trips detected while the app was in the background are waiting in the inbox.
    if (state == AppLifecycleState.resumed) {
      ref.read(tripsProvider.notifier).importPending();
      // Restarts the service if it died and re-syncs live status.
      ref.read(trackingProvider.notifier).refreshFromService();
      ref.read(accountProvider.notifier).checkSession();
    }
  }

  void _open(int i) {
    HapticFeedback.selectionClick();
    if (i != _index) return setState(() => _index = i);
    // Tapping the page you are on goes back to its top.
    final scroll = _scrolls[i];
    if (!scroll.hasClients) return;
    MediaQuery.disableAnimationsOf(context)
        ? scroll.jumpTo(0)
        : scroll.animateTo(0, duration: Motion.slow, curve: Motion.curve);
  }

  @override
  Widget build(BuildContext context) {
    // Background work that keeps names, commute alerts and sharing current.
    ref
      ..watch(placeGeocoderProvider)
      ..watch(commuteSyncProvider)
      ..watch(anonymousLinkProvider);

    // Tablets, unfolded foldables and landscape phones get a side rail, so
    // the bar does not eat height or stretch across a wide screen.
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final pages = LazyTabs(index: _index, children: [
      for (var i = 0; i < _tabs.length; i++)
        PrimaryScrollController(controller: _scrolls[i], child: ReadableWidth(child: _tabs[i])),
    ]);

    return PopScope(
      // Back goes to Home first, then leaves the app.
      canPop: _index == 0,
      onPopInvokedWithResult: (left, _) {
        if (!left) setState(() => _index = 0);
      },
      child: wide
          ? Scaffold(
              body: Row(children: [
                _Rail(index: _index, onOpen: _open, destinations: _destinations),
                const VerticalDivider(width: 1),
                Expanded(child: pages),
              ]),
            )
          : Scaffold(
              body: pages,
              bottomNavigationBar: DecoratedBox(
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.line))),
                child: NavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: _open,
                  destinations: [
                    for (final (icon, selected, label) in _destinations)
                      NavigationDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: label),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.index, required this.onOpen, required this.destinations});
  final int index;
  final ValueChanged<int> onOpen;
  final List<(IconData, IconData, String)> destinations;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppColors.surface,
        child: SafeArea(
          right: false,
          // Scrolls when a landscape phone is too short for five entries.
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              primary: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(
                  child: NavigationRail(
                    labelType: NavigationRailLabelType.all,
                    groupAlignment: -0.6,
                    selectedIndex: index,
                    onDestinationSelected: onOpen,
                    destinations: [
                      for (final (icon, selected, label) in destinations)
                        NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: Text(label)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
