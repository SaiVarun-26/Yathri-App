import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../analytics/presentation/insights_screen.dart';
import '../../places/providers/places_providers.dart';
import '../../reminders/providers/commute_providers.dart';
import '../../diary/presentation/diary_screen.dart';
import '../../rewards/presentation/rewards_screen.dart';
import '../../transparency/presentation/privacy_screen.dart';
import '../../trips/providers/tracking_providers.dart';
import '../../trips/providers/trip_providers.dart';
import 'home_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  int _index = 0;

  static const _tabs = <Widget>[
    HomeScreen(),
    DiaryScreen(),
    InsightsScreen(),
    RewardsScreen(),
    PrivacyScreen(),
  ];

  /// Icon, selected icon and label, in the order of [_tabs].
  static const _destinations = <(IconData, IconData, String)>[
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.menu_book_outlined, Icons.menu_book_rounded, 'Diary'),
    (Icons.insights_outlined, Icons.insights_rounded, 'Insights'),
    (Icons.emoji_events_outlined, Icons.emoji_events_rounded, 'Rewards'),
    (Icons.shield_outlined, Icons.shield_rounded, 'Privacy'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Trips detected while the app was in the background are waiting in the inbox.
    if (state == AppLifecycleState.resumed) {
      ref.read(tripsProvider.notifier).importPending();
      // Restarts the service if it died and re-syncs live status.
      ref.read(trackingProvider.notifier).refreshFromService();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Background work that keeps names and commute alerts current.
    ref.watch(placeGeocoderProvider);
    ref.watch(commuteSyncProvider);
    void open(int i) {
      HapticFeedback.selectionClick();
      setState(() => _index = i);
    }

    // Tablets, unfolded foldables and landscape phones get a side rail, so
    // the bar does not eat height or stretch across a wide screen.
    final wide = MediaQuery.sizeOf(context).width >= 700;

    final page = ReadableWidth(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, anim) =>
            FadeTransition(opacity: anim, child: child),
        child: KeyedSubtree(key: ValueKey(_index), child: _tabs[_index]),
      ),
    );

    if (wide) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              // Scrolls when a landscape phone is too short for five entries.
              LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: IntrinsicHeight(
                      child: NavigationRail(
                        backgroundColor: AppColors.naturalWhite,
                        indicatorColor: AppColors.forestSoft,
                        labelType: NavigationRailLabelType.all,
                        groupAlignment: -0.6,
                        selectedIndex: _index,
                        onDestinationSelected: open,
                        destinations: [
                          for (final (icon, selected, label) in _destinations)
                            NavigationRailDestination(
                              icon: Icon(icon),
                              selectedIcon: Icon(selected),
                              label: Text(label),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: page),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: page,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: open,
        destinations: [
          for (final (icon, selected, label) in _destinations)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selected),
              label: label,
            ),
        ],
      ),
    );
  }
}
