import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alerts/data/firebase_alerts_repository.dart';
import '../../alerts/domain/local_alert.dart';
import '../../auth/providers/auth_providers.dart';
import '../../fuel/domain/fuel_profile.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../government/data/region_loader.dart';
import '../../government/domain/region_config.dart';
import '../../government/regions/regions.dart';
import '../../milestones/domain/milestone_card.dart';
import '../../places/providers/places_providers.dart';
import '../../reminders/domain/smart_reminders.dart';
import '../../rewards/domain/goals.dart';
import '../../rewards/domain/rewards.dart';
import '../../rewards/providers/goals_providers.dart';
import '../../trips/domain/trip.dart';
import '../../trips/domain/zone.dart';
import '../../trips/providers/trip_providers.dart';
import '../domain/home_summary.dart';
import '../domain/insights_engine.dart';
import '../domain/period_stats.dart';
import '../domain/travel_analytics.dart';

/// Re-evaluates date-dependent providers every minute without a rebuild storm.
final clockProvider = StreamProvider<DateTime>((ref) async* {
  yield DateTime.now();
  yield* Stream.periodic(const Duration(minutes: 1), (_) => DateTime.now());
});

final nowProvider = Provider<DateTime>(
  (ref) => ref.watch(clockProvider).value ?? DateTime.now(),
);

/// Today at midnight. For everything that changes from day to day and not from
/// minute to minute, so that it is worked out once a day.
final dayProvider = Provider<DateTime>((ref) => ref.watch(nowProvider.select(DateRanges.startOfDay)));

final todaysTripsProvider = Provider<List<Trip>>((ref) {
  final start = ref.watch(dayProvider);
  return DateRanges.within(
    ref.watch(tripListProvider),
    start,
    start.add(const Duration(days: 1)),
  ).toList();
});

/// Today, this week and this month, with fuel, for the Home screen.
final homeSummaryProvider = Provider<HomeSummary>(
  (ref) => HomeSummary.build(
    ref.watch(tripListProvider),
    ref.watch(fuelProfileValueProvider),
    ref.watch(nowProvider),
    namer: ref.watch(placeNamerProvider),
    streakDays: ref.watch(rewardsProvider).streakDays,
  ),
);

/// Distance on each day of this week, Monday first, in kilometres.
final weekDistancesProvider = Provider<List<double>>((ref) {
  final monday = DateRanges.startOfWeek(ref.watch(dayProvider));
  final km = List.filled(7, 0.0);
  for (final t in DateRanges.within(ref.watch(tripListProvider), monday, DateTime(monday.year, monday.month, monday.day + 7))) {
    km[t.startTime.weekday - DateTime.monday] += t.distanceKm;
  }
  return km;
});

/// Fuel used and spent for today, this week, month, year and all time.
final fuelSummaryProvider = Provider<FuelSummary>(
  (ref) => FuelSummary.of(
    ref.watch(tripListProvider),
    ref.watch(fuelProfileValueProvider),
    ref.watch(nowProvider),
  ),
);

final maintenanceProvider = Provider<MaintenanceStatus?>(
  (ref) => FuelCalculator.maintenance(
    ref.watch(tripListProvider),
    ref.watch(fuelProfileValueProvider),
  ),
);

/// The one most useful sentence for the Home screen.
final smartInsightProvider = Provider<Insight>(
  (ref) => SmartInsights.pick(
    trips: ref.watch(tripListProvider),
    now: ref.watch(nowProvider),
    profile: ref.watch(fuelProfileValueProvider),
    namer: ref.watch(placeNamerProvider),
  ),
);

/// Which period the Insights page is showing.
class InsightPeriodNotifier extends Notifier<InsightPeriod> {
  @override
  InsightPeriod build() => InsightPeriod.month;

  void select(InsightPeriod period) => state = period;
}

final insightPeriodProvider =
    NotifierProvider<InsightPeriodNotifier, InsightPeriod>(
      InsightPeriodNotifier.new,
    );

final travelAnalyticsProvider = Provider<TravelAnalytics>(
  (ref) => TravelAnalytics.build(
    allTrips: ref.watch(tripListProvider),
    period: ref.watch(insightPeriodProvider),
    now: ref.watch(nowProvider),
    profile: ref.watch(fuelProfileValueProvider),
    namer: ref.watch(placeNamerProvider),
  ),
);

final rewardsProvider = Provider<RewardsState>(
  (ref) => RewardsEngine.evaluate(
    ref.watch(tripListProvider),
    now: ref.watch(dayProvider),
  ),
);

final goalProgressProvider = Provider<List<GoalProgress>>(
  (ref) => GoalsEngine.evaluate(
    ref.watch(tripListProvider),
    ref.watch(goalsValueProvider),
    ref.watch(fuelProfileValueProvider),
    ref.watch(dayProvider),
  ),
);

final remindersProvider = NotifierProvider<_Reminders, List<SmartReminder>>(_Reminders.new);

/// Looks every minute, but only speaks up when a reminder comes or goes.
class _Reminders extends Notifier<List<SmartReminder>> {
  @override
  bool updateShouldNotify(List<SmartReminder> previous, List<SmartReminder> next) => !listEquals(previous, next);

  @override
  List<SmartReminder> build() {
    final namer = ref.watch(placeNamerProvider);
    return SmartReminderEngine.remindersFor(ref.watch(tripListProvider), ref.watch(nowProvider), nameOf: namer.name);
  }
}

/// Shareable recap of the current week.
final weeklyMilestoneProvider = Provider<MilestoneCard?>(
  (ref) => MilestoneGenerator.weekly(
    ref.watch(tripListProvider),
    ref.watch(dayProvider),
    ref.watch(fuelProfileValueProvider),
  ),
);

final alertsRepositoryProvider = Provider.family<AlertsRepository, RegionConfig>((ref, region) {
  if (ref.watch(firebaseAvailableProvider)) {
    return FirebaseAlertsRepository(FirebaseDatabase.instance, region);
  }
  return EmptyAlertsRepository();
});

final alertsProvider = StreamProvider.family<List<LocalAlert>, RegionConfig>((ref, region) {
  // Database rules require a signed-in user; subscribing earlier would fail
  // permanently. Re-evaluates when the anonymous session resolves.
  final session = ref.watch(authSessionProvider).value;
  if (session == null || !session.cloud) {
    return Stream.value(const <LocalAlert>[]);
  }
  return ref.watch(alertsRepositoryProvider(region)).watch();
});

final _regionOfProvider =
    FutureProvider.family<RegionConfig?, Zone>((ref, zone) => RegionLoader.ofZone(zone));

/// Alerts still in force where the last trip ended, or everywhere before the
/// first trip. Follows the clock, so an alert disappears when it expires even
/// if the app stays open.
///
/// Every region's alerts are read and the choice is made here, so the server
/// is never told where the phone is.
final activeAlertsProvider = Provider<List<LocalAlert>>((ref) {
  final now = ref.watch(nowProvider);
  final last = ref.watch(tripListProvider.select((trips) => trips.isEmpty ? null : trips.first.destinationZone));
  final here = last == null ? null : ref.watch(_regionOfProvider(last)).value;
  final all = {
    for (final r in Regions.all) r: ref.watch(alertsProvider(r)).value ?? const <LocalAlert>[],
  };
  return [
    for (final MapEntry(key: region, value: alerts) in all.entries)
      if (last == null || region == here)
        for (final a in alerts)
          if (a.isActive(now)) a,
  ]..sort((a, b) => b.issuedAt.compareTo(a.issuedAt));
});
