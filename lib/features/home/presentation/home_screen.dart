import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/panel.dart';
import '../../../core/widgets/skeleton.dart';
import '../../alerts/domain/local_alert.dart';
import '../../analytics/presentation/insight_icons.dart';
import '../../analytics/providers/analytics_providers.dart';
import '../../auth/presentation/account_avatar.dart';
import '../../auth/providers/auth_providers.dart';
import '../../fuel/domain/fuel_profile.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../reminders/domain/smart_reminders.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../trips/presentation/widgets/status_panel.dart';
import '../../trips/presentation/widgets/trip_row.dart';
import '../../trips/providers/trip_providers.dart';
import 'widgets/notice.dart';
import 'widgets/week_bars.dart';

/// The day at a glance. Top to bottom: what is happening now, anything that
/// needs attention, today, its trips, one thing worth knowing, then the week
/// and the month. Each section listens only to what it shows.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.read(tripsProvider.notifier).importPending(),
          child: ListView(
            key: const PageStorageKey('home'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(Gaps.page, Gaps.m, Gaps.page, Gaps.xxl),
            children: const [
              _Header(),
              SizedBox(height: Gaps.l),
              StatusPanel(),
              _Notices(),
              _Days(),
            ],
          ),
        ),
      );
}

/// Today, this week and this month, or what stands in for them until the first
/// trip.
class _Days extends ConsumerWidget {
  const _Days();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(tripsProvider.select((t) => t.isLoading && !t.hasValue));
    if (loading) return const _Loading();
    if (ref.watch(tripListProvider.select((t) => t.isEmpty))) {
      return const Padding(
        padding: EdgeInsets.only(top: Gaps.xl),
        child: EmptyState(
          icon: Icons.route_rounded,
          title: 'Just go about your day',
          message: 'Your first trip appears here shortly after you arrive. After a few, FlowAtlas starts to point out '
              'patterns, delays and ways to save.',
        ),
      );
    }
    return const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Today(),
      _TripsToday(),
      _GoodToKnow(),
      _ThisWeek(),
      _ThisMonth(),
    ]);
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionHeader('Today'),
        Skeleton(
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SkeletonBlock(width: 140, height: 34),
              SizedBox(height: Gaps.m),
              SkeletonBlock(width: 200),
              SizedBox(height: Gaps.xl),
              SkeletonBlock(height: 44),
            ]),
          ),
        ),
        SizedBox(height: Gaps.m),
        TripListSkeleton(rows: 3),
      ]);
}

String _time(Duration d) => d.inSeconds < 30 ? '0 min' : Fmt.duration(d);

class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final (greeting, date) = ref.watch(
      nowProvider.select((now) => (Fmt.greeting(now), DateFormat('EEEE, d MMMM').format(now))),
    );
    final account = ref.watch(currentAccountProvider);
    final name = account?.firstName ?? '';
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(date, style: text.bodySmall),
          const SizedBox(height: 2),
          Semantics(
            header: true,
            child: Text(
              name.isEmpty ? greeting : '$greeting, $name',
              style: text.headlineMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ]),
      ),
      const SizedBox(width: Gaps.m),
      IconButton(
        tooltip: 'Account and settings',
        padding: EdgeInsets.zero,
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
        icon: AccountAvatar(account, size: 40),
      ),
    ]);
  }
}

/// Road alerts, reminders and the vehicle service, when there are any.
class _Notices extends ConsumerWidget {
  const _Notices();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final maintenance = ref.watch(maintenanceProvider);
    final notices = [
      for (final a in ref.watch(activeAlertsProvider).take(2))
        Notice(
          urgent: true,
          icon: switch (a.type) {
            AlertType.roadClosure => Icons.block_rounded,
            AlertType.weather => Icons.thunderstorm_outlined,
            AlertType.construction => Icons.construction_rounded,
            AlertType.festival => Icons.celebration_outlined,
            AlertType.tourism => Icons.landscape_outlined,
          },
          title: a.title,
          message: a.message,
        ),
      for (final r in ref.watch(remindersProvider))
        Notice(
          icon: switch (r.kind) {
            ReminderKind.upcoming => Icons.schedule_rounded,
            ReminderKind.runningLate => Icons.timer_outlined,
            ReminderKind.missed => Icons.help_outline_rounded,
          },
          title: r.title,
          message: r.body,
        ),
      if (maintenance != null && maintenance.fraction >= 0.9)
        Notice(
          urgent: maintenance.due,
          icon: Icons.build_outlined,
          title: maintenance.due ? 'Vehicle service is due' : 'Vehicle service due soon',
          message: '${maintenance.kmSinceService.round()} km driven or ridden since the last one.',
          action: TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () {
              HapticFeedback.mediumImpact();
              ref.read(fuelProfileProvider.notifier).markServiced();
            },
            child: const Text('Mark as done'),
          ),
        ),
    ];
    return Column(children: [
      for (final n in notices) Padding(padding: const EdgeInsets.only(top: Gaps.m), child: n),
    ]);
  }
}

class _Today extends ConsumerWidget {
  const _Today();

  static const _meanings = {
    'Stuck in traffic': 'Time in a car, bike, bus, auto or taxi going slower than about 20 km an hour.',
    'Green score':
        'How clean your travel was. 100 means no pollution, like walking or cycling. 0 is the same as going everywhere by car.',
    'Fuel cost': 'Worked out from the mileage and fuel price you entered for your vehicle.',
    'Money spent': 'Fuel for your own car or bike, plus estimated fares for buses, autos, taxis and trains.',
    'Average day': 'How long you travel on days when you go out.',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    // The summary is worked out again every minute. Only words that really
    // change redraw this.
    final d = ref.watch(homeSummaryProvider.select((s) => (
          km: Fmt.km(s.today.distanceKm),
          trend: _trend(s.dayTrend, 'yesterday by this time') ?? 'travelled today',
          trips: s.today.tripCount,
          time: _time(s.today.duration),
          stuck: _time(s.trafficToday),
          fuel: Fmt.rupees(s.fuel.today.costInr),
          green: s.ecoScoreToday == null ? '–' : '${s.ecoScoreToday}',
          streak: s.streakDays,
          place: s.mostVisitedPlace,
        )));
    final showFuel = ref.watch(fuelProfileValueProvider.select((p) => p.vehicleType != VehicleType.none));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Today', trailing: MeaningsButton(_meanings)),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FitText(d.km, style: text.displaySmall),
          const SizedBox(height: Gaps.xs),
          Text(d.trend, style: text.bodySmall),
          const Padding(padding: EdgeInsets.symmetric(vertical: Gaps.l), child: Divider()),
          FigureGrid(columns: 3, figures: [
            ('${d.trips}', d.trips == 1 ? 'Trip' : 'Trips'),
            (d.time, 'Travel time'),
            (d.stuck, 'Stuck in traffic'),
            if (showFuel) (d.fuel, 'Fuel cost'),
            (d.green, 'Green score'),
          ]),
          if (d.streak >= 2 || d.place != null) const SizedBox(height: Gaps.l),
          if (d.streak >= 2)
            Text('${d.streak} green days in a row, without a car, bike or auto.', style: text.bodySmall),
          if (d.place != null) Text('Visited most in the last 30 days: ${d.place}.', style: text.bodySmall),
        ]),
      ),
    ]);
  }
}

class _TripsToday extends ConsumerWidget {
  const _TripsToday();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(todaysTripsProvider);
    if (trips.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: Gaps.m),
        child: Text(
          'No trips yet today. They appear here as you travel.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    return Padding(padding: const EdgeInsets.only(top: Gaps.m), child: TripList(trips: trips));
  }
}

class _GoodToKnow extends ConsumerWidget {
  const _GoodToKnow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insight = ref.watch(smartInsightProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('Good to know'),
      AnimatedSwitcher(
        duration: Motion.normal,
        child: Notice(
          key: ValueKey(insight.title),
          icon: insightIcon(insight.kind),
          title: insight.title,
          message: insight.body,
        ),
      ),
    ]);
  }
}

class _ThisWeek extends ConsumerWidget {
  const _ThisWeek();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final d = ref.watch(homeSummaryProvider.select((s) => (
          trend: _trend(s.weekTrend, 'last week at this point') ?? 'Nothing to compare with last week yet',
          km: Fmt.km(s.week.distanceKm),
          time: _time(s.week.duration),
          fuel: Fmt.rupees(s.fuel.week.costInr),
          mode: s.week.dominantMode?.label ?? '–',
        )));
    final showFuel = ref.watch(fuelProfileValueProvider.select((p) => p.vehicleType != VehicleType.none));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('This week'),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(d.trend, style: text.bodySmall),
          const SizedBox(height: Gaps.l),
          WeekBars(
            km: ref.watch(weekDistancesProvider),
            today: ref.watch(dayProvider.select((d) => d.weekday - DateTime.monday)),
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: Gaps.l), child: Divider()),
          FigureGrid(figures: [
            (d.km, 'Distance'),
            (d.time, 'Travel time'),
            if (showFuel) (d.fuel, 'Fuel cost'),
            (d.mode, 'Most used'),
          ]),
        ]),
      ),
    ]);
  }
}

class _ThisMonth extends ConsumerWidget {
  const _ThisMonth();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(homeSummaryProvider.select((s) => (
          km: Fmt.km(s.month.distanceKm),
          trips: '${s.month.tripCount}',
          money: Fmt.rupees(s.moneyThisMonth),
          fuel: Fmt.rupees(s.fuel.month.costInr),
          day: _time(s.avgDailyTravel),
          trip: Fmt.km(s.month.distanceKm / (s.month.tripCount == 0 ? 1 : s.month.tripCount)),
        )));
    final showFuel = ref.watch(fuelProfileValueProvider.select((p) => p.vehicleType != VehicleType.none));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('This month'),
      PanelList(children: [
        PanelRow(title: 'Distance', value: d.km),
        PanelRow(title: 'Trips', value: d.trips),
        PanelRow(title: 'Money spent', value: d.money),
        if (showFuel) PanelRow(title: 'Fuel cost', value: d.fuel),
        PanelRow(title: 'Average day', value: d.day),
        PanelRow(title: 'Average trip', value: d.trip),
      ]),
    ]);
  }
}

/// "12% more than …", or null when there is nothing to compare with.
String? _trend(double? change, String against) {
  if (change == null) return null;
  final percent = (change.abs() * 100).round();
  if (percent < 3) return 'About the same as $against';
  return '$percent% ${change > 0 ? 'more' : 'less'} than $against';
}
