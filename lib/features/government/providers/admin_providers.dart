import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/india_time.dart';
import '../../alerts/data/firebase_alerts_repository.dart';
import '../../alerts/domain/local_alert.dart';
import '../data/active_phones.dart';
import '../data/demo_data.dart';
import '../data/gov_trip_reader.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/daily_overview.dart';
import '../domain/district.dart';
import '../domain/district_traffic.dart';
import '../domain/mobility_analytics.dart';
import '../domain/traffic_filter.dart';
import '../domain/travel_totals.dart';

/// True when the portal is showing synthetic data instead of the backend.
final adminDemoModeProvider = Provider<bool>((ref) => false);

/// The signed-in officer. Data providers watch this, so signing in as someone
/// else always starts a fresh read instead of keeping the previous result.
final adminUserProvider = StreamProvider<User?>((ref) {
  if (ref.watch(adminDemoModeProvider)) return Stream.value(null);
  return FirebaseAuth.instance.authStateChanges();
});

/// Indian time to the hour. A portal left open on a wall must roll over to a
/// new "today" by itself, even if no trip arrives at midnight.
final portalHourProvider = NotifierProvider<PortalHour, DateTime>(PortalHour.new);

class PortalHour extends Notifier<DateTime> {
  @override
  DateTime build() {
    if (ref.watch(adminDemoModeProvider)) return _toHour(DemoData.clock());
    final timer = Timer.periodic(const Duration(seconds: 20), (_) => state = _toHour(IndiaTime.now()));
    ref.onDispose(timer.cancel);
    return _toHour(IndiaTime.now());
  }

  static DateTime _toHour(DateTime t) => DateTime(t.year, t.month, t.day, t.hour);
}

class TrafficFilterNotifier extends Notifier<TrafficFilter> {
  @override
  TrafficFilter build() => const TrafficFilter();

  void setDayPart(DayPart part) => state = state.withDayPart(part);
  void setHour(int? hour) => state = state.withHour(hour);
  void setDayKind(DayKind kind) => state = state.withDayKind(kind);
  void setWindow(DateWindow window) => state = state.withWindow(window);
  void setCustomDates(DateTime from, DateTime to) =>
      state = state.withWindow(DateWindow.custom, from: from, to: to);
}

final trafficFilterProvider =
    NotifierProvider<TrafficFilterNotifier, TrafficFilter>(TrafficFilterNotifier.new);

/// The district the map is zoomed into. Null shows the whole state.
class SelectedDistrictNotifier extends Notifier<District?> {
  @override
  District? build() => null;

  void select(District? district) => state = district;
}

final selectedDistrictProvider =
    NotifierProvider<SelectedDistrictNotifier, District?>(SelectedDistrictNotifier.new);

/// The last 30 days, always live. Every preset and the Home page read this, so
/// switching between them is instant.
final recentSnapshotProvider = StreamProvider<GovSnapshot>((ref) {
  if (ref.watch(adminDemoModeProvider)) {
    return Stream.value(GovSnapshot(trips: DemoData.generate(), receivedAt: DateTime.now()));
  }
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  final today = ref.watch(portalHourProvider.select((h) => DateTime(h.year, h.month, h.day)));
  return GovTripReader(FirebaseDatabase.instance).watch(from: const TrafficFilter().range(today).$1);
});

/// Trips for a custom range of dates, which may be older than 30 days.
final _customSnapshotProvider = StreamProvider.family<GovSnapshot, (DateTime, DateTime)>((ref, dates) {
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  return GovTripReader(FirebaseDatabase.instance).watch(from: dates.$1, to: dates.$2);
});

/// The trips behind the current filter.
final adminSnapshotProvider = Provider<AsyncValue<GovSnapshot>>((ref) {
  final (from, to) = ref.watch(trafficFilterProvider.select(
    (f) => f.window == DateWindow.custom ? (f.customFrom, f.customTo) : (null, null),
  ));
  if (from == null || to == null || ref.watch(adminDemoModeProvider)) return ref.watch(recentSnapshotProvider);
  final dates = const TrafficFilter().withWindow(DateWindow.custom, from: from, to: to).range(from);
  return ref.watch(_customSnapshotProvider(dates));
});

/// Every trip loaded for the current filter, before it is applied.
final adminTripsProvider = Provider<AsyncValue<List<AnonymousTripSummary>>>(
  (ref) => ref.watch(adminSnapshotProvider).whenData((s) => s.trips),
);

/// Trips on the chosen dates and days, at any time of day.
final _datedTripsProvider = Provider<AsyncValue<List<AnonymousTripSummary>>>((ref) {
  // Moving the time slider must not filter the dates again.
  final filter = ref.watch(trafficFilterProvider.select((f) => f.withDayPart(DayPart.all)));
  final now = ref.watch(portalHourProvider);
  return ref.watch(adminTripsProvider).whenData((t) => filter.onDates(t, now));
});

/// Trips that match every filter.
final filteredTripsProvider = Provider<AsyncValue<List<AnonymousTripSummary>>>((ref) {
  final filter = ref.watch(trafficFilterProvider);
  return ref.watch(_datedTripsProvider).whenData(
        (trips) => [for (final t in trips) if (filter.containsHour(t.hour)) t],
      );
});

final mobilitySummaryProvider = Provider<AsyncValue<MobilitySummary>>((ref) {
  return ref.watch(filteredTripsProvider).whenData((trips) => const MobilityAnalytics().summarise(trips));
});

/// Clear-road speeds, learned from the last 30 days whatever the filter, so a
/// rush hour is still compared with free-flowing roads.
final congestionModelProvider = Provider<CongestionModel>((ref) {
  final recent = ref.watch(recentSnapshotProvider).value?.trips ?? const [];
  return CongestionModel.learn(recent.isNotEmpty ? recent : ref.watch(adminTripsProvider).value ?? const []);
});

/// Every district's figures for the current filters, busiest first.
final districtTrafficProvider = Provider<List<DistrictTraffic>>(
  (ref) => DistrictTrafficBuilder.build(
    ref.watch(filteredTripsProvider).value ?? const [],
    ref.watch(congestionModelProvider),
  ),
);

/// Trips today per district, whatever the filter. 0 when under the minimum.
final districtTodayProvider = Provider<Map<District, int>>((ref) {
  final now = ref.watch(portalHourProvider);
  final trips = const TrafficFilter(window: DateWindow.today)
      .apply(ref.watch(recentSnapshotProvider).value?.trips ?? const [], now);
  return {
    for (final d in DistrictTrafficBuilder.build(trips, ref.watch(congestionModelProvider))) d.district: d.trips,
  };
});

/// What the strongest colour on the map stands for, in trips.
final mapScaleProvider = Provider<int>((ref) => DistrictTrafficBuilder.busiest(
      ref.watch(_datedTripsProvider).value ?? const [],
      ref.watch(trafficFilterProvider),
      district: ref.watch(selectedDistrictProvider),
    ));

/// Everything the district view shows beyond [DistrictTraffic].
final districtDetailProvider =
    Provider.family<({List<HeatCell> heat, MobilitySummary summary}), District>((ref, district) {
  final trips = ref.watch(filteredTripsProvider).value ?? const <AnonymousTripSummary>[];
  final local = trips.where((t) => DistrictTrafficBuilder.touches(t, district)).toList();
  return (
    heat: DistrictTrafficBuilder.heat(local, district),
    summary: const MobilityAnalytics().summarise(local),
  );
});

/// Trips by hour for a district or the whole state, and which hours to mark.
/// Covers the whole day whatever the time filter, so the chosen hours can be
/// compared with the rest. With no time chosen, the busiest are marked.
final dayHoursProvider = Provider.family<({List<int> hourly, List<int> marked}), District?>((ref, district) {
  final day = ref.watch(_wholeDayProvider(district));
  final filter = ref.watch(trafficFilterProvider);
  final chosen = [for (var h = 0; h < 24; h++) if (filter.containsHour(h)) h];
  return (hourly: day.hourly, marked: chosen.length == 24 ? day.peakHours : chosen);
});

final _wholeDayProvider = Provider.family<MobilitySummary, District?>((ref, district) {
  final trips = ref.watch(_datedTripsProvider).value ?? const <AnonymousTripSummary>[];
  return const MobilityAnalytics().summarise(
    district == null ? trips : [for (final t in trips) if (DistrictTrafficBuilder.touches(t, district)) t],
  );
});

/// Today at a glance, for the Home page.
final dailyOverviewProvider = Provider<AsyncValue<DailyOverview>>((ref) {
  final now = ref.watch(portalHourProvider);
  final model = ref.watch(congestionModelProvider);
  return ref.watch(recentSnapshotProvider).whenData((s) => DailyOverview.build(s.trips, model, now));
});

/// Phones that shared a trip, by day.
final activePhonesProvider = StreamProvider<Map<DateTime, int>>((ref) {
  if (ref.watch(adminDemoModeProvider)) {
    final now = DemoData.clock();
    DateTime day(int back) => DateTime(now.year, now.month, now.day - back);
    return Stream.value({day(0): 212, day(1): 226});
  }
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  return FirebaseActivePhones(FirebaseDatabase.instance).watch();
});

/// Weekdays against weekends on the chosen dates, whatever the day filter.
final weekSplitProvider = Provider<(TravelTotals, TravelTotals)>((ref) {
  final filter = ref.watch(trafficFilterProvider);
  final now = ref.watch(portalHourProvider);
  final trips = ref.watch(adminTripsProvider).value ?? const [];
  final model = ref.watch(congestionModelProvider);
  TravelTotals of(DayKind kind) => TravelTotals.of(filter.withDayKind(kind).apply(trips, now), model);
  return (of(DayKind.weekday), of(DayKind.weekend));
});

/// The last twelve months. Loaded once, when the Analytics page is opened.
final monthlyTrendProvider =
    FutureProvider.autoDispose<({List<(DateTime, TravelTotals)> months, bool truncated})>((ref) async {
  final today = ref.watch(portalHourProvider.select((h) => DateTime(h.year, h.month, h.day)));
  final from = DateTime(today.year, today.month - 11);
  final GovSnapshot year;
  if (ref.watch(adminDemoModeProvider)) {
    year = GovSnapshot(trips: DemoData.generate(days: today.difference(from).inDays + 1), receivedAt: today);
  } else {
    if (ref.watch(adminUserProvider).value == null) return (months: const <(DateTime, TravelTotals)>[], truncated: false);
    year = await GovTripReader(FirebaseDatabase.instance).load(from: from);
  }
  return (months: monthlyTotals(year.trips, CongestionModel.learn(year.trips)), truncated: year.truncated);
});

/// True while connected, false while the connection is down.
final portalConnectionProvider = StreamProvider<bool>((ref) {
  if (ref.watch(adminDemoModeProvider)) return Stream.value(true);
  return GovTripReader(FirebaseDatabase.instance).connection();
});

// Public advisories -------------------------------------------------------

final advisoriesPublisherProvider = Provider<AlertsPublisher?>(
  (ref) => ref.watch(adminDemoModeProvider) ? null : FirebaseAlertsRepository(FirebaseDatabase.instance),
);

final advisoriesProvider = StreamProvider<List<LocalAlert>>((ref) {
  if (ref.watch(adminDemoModeProvider)) return Stream.value(const []);
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  return FirebaseAlertsRepository(FirebaseDatabase.instance).watch();
});
