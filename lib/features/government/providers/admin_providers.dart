import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alerts/data/firebase_alerts_repository.dart';
import '../../alerts/domain/local_alert.dart';
import '../data/demo_data.dart';
import '../data/gov_trip_reader.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/daily_overview.dart';
import '../domain/area_traffic.dart';
import '../domain/mobility_analytics.dart';
import '../domain/region.dart';
import '../domain/traffic_filter.dart';
import '../domain/travel_totals.dart';

/// The client this dashboard is for: its geography, labels, clock and data
/// path. Set once, from the signed-in account's claims, for as long as the
/// dashboard is open. Everything below reads from it.
final regionProvider = Provider<Region>((ref) => throw StateError('Open the dashboard with a region'));

/// True when the portal is showing synthetic data instead of the backend.
final adminDemoModeProvider = Provider<bool>((ref) => false);

/// The database behind the portal.
final portalDatabaseProvider = Provider<FirebaseDatabase>((ref) => FirebaseDatabase.instance);

/// The signed-in officer. Data providers watch this, so signing in as someone
/// else always starts a fresh read instead of keeping the previous result.
final adminUserProvider = StreamProvider<User?>((ref) {
  if (ref.watch(adminDemoModeProvider)) return Stream.value(null);
  return FirebaseAuth.instance.authStateChanges();
});

/// Local time in the region, to the hour. A portal left open on a wall must roll over to a
/// new "today" by itself, even if no trip arrives at midnight.
final portalHourProvider = NotifierProvider<PortalHour, DateTime>(PortalHour.new);

class PortalHour extends Notifier<DateTime> {
  @override
  DateTime build() {
    final clock = ref.watch(regionProvider).config.clock;
    if (ref.watch(adminDemoModeProvider)) return _toHour(DemoData.now(clock));
    final timer = Timer.periodic(const Duration(seconds: 20), (_) => state = _toHour(clock.now()));
    ref.onDispose(timer.cancel);
    return _toHour(clock.now());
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

  /// All of today, as the Home page counts it.
  void showToday() => state = const TrafficFilter(window: DateWindow.today);
}

final trafficFilterProvider =
    NotifierProvider<TrafficFilterNotifier, TrafficFilter>(TrafficFilterNotifier.new);

/// The area the map is zoomed into. Null shows the whole region.
class SelectedAreaNotifier extends Notifier<Area?> {
  @override
  Area? build() => null;

  void select(Area? area) => state = area;
}

final selectedAreaProvider =
    NotifierProvider<SelectedAreaNotifier, Area?>(SelectedAreaNotifier.new);

final _readerProvider = Provider<GovTripReader>(
  (ref) => GovTripReader(ref.watch(portalDatabaseProvider), ref.watch(regionProvider)),
);

/// The last 30 days, always live. Every preset and the Home page read this, so
/// switching between them is instant.
final recentSnapshotProvider = StreamProvider<GovSnapshot>((ref) {
  if (ref.watch(adminDemoModeProvider)) {
    return Stream.value(GovSnapshot(trips: DemoData.generate(ref.watch(regionProvider)), receivedAt: DateTime.now()));
  }
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  final today = ref.watch(portalHourProvider.select((h) => DateTime(h.year, h.month, h.day)));
  return ref.watch(_readerProvider).watch(from: const TrafficFilter().range(today).$1);
});

/// Trips for a custom range of dates, which may be older than 30 days.
final _customSnapshotProvider = StreamProvider.family<GovSnapshot, (DateTime, DateTime)>((ref, dates) {
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  return ref.watch(_readerProvider).watch(from: dates.$1, to: dates.$2);
});

/// Reads the trips again after an error.
void reloadTrips(WidgetRef ref) => ref
  ..invalidate(recentSnapshotProvider)
  ..invalidate(_customSnapshotProvider);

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
  final analytics = MobilityAnalytics(ref.watch(regionProvider));
  return ref.watch(filteredTripsProvider).whenData(analytics.summarise);
});

/// Clear-road speeds, learned from the last 30 days whatever the filter, so a
/// rush hour is still compared with free-flowing roads.
final congestionModelProvider = Provider<CongestionModel>((ref) {
  final recent = ref.watch(recentSnapshotProvider).value?.trips ?? const [];
  return CongestionModel.learn(recent.isNotEmpty ? recent : ref.watch(adminTripsProvider).value ?? const []);
});

/// Figures for the current filters for each area directly inside another, or
/// on the first level when that is null, busiest first.
final areaTrafficProvider = Provider.family<List<AreaTraffic>, Area?>((ref, inside) {
  final region = ref.watch(regionProvider);
  return AreaTrafficBuilder.build(
    ref.watch(filteredTripsProvider).value ?? const [],
    ref.watch(congestionModelProvider),
    region,
    areas: region.childrenOf(inside),
  );
});

/// The same for every one of the smallest areas, such as all districts.
final smallestAreasProvider = Provider<List<AreaTraffic>>(
  (ref) => AreaTrafficBuilder.build(
    ref.watch(filteredTripsProvider).value ?? const [],
    ref.watch(congestionModelProvider),
    ref.watch(regionProvider),
  ),
);

/// Trips today for the areas on one level, whatever the filter. 0 when under
/// the minimum.
final areaTodayProvider = Provider.family<Map<Area, int>, int>((ref, level) {
  final region = ref.watch(regionProvider);
  final now = ref.watch(portalHourProvider);
  final trips = const TrafficFilter(window: DateWindow.today)
      .apply(ref.watch(recentSnapshotProvider).value?.trips ?? const [], now);
  final areas = [for (final a in region.areas) if (a.level == level) a];
  return {
    for (final a in AreaTrafficBuilder.build(trips, ref.watch(congestionModelProvider), region, areas: areas))
      a.area: a.trips,
  };
});

/// What the strongest colour on the map stands for, in trips.
final mapScaleProvider = Provider<int>((ref) => AreaTrafficBuilder.busiest(
      ref.watch(_datedTripsProvider).value ?? const [],
      ref.watch(trafficFilterProvider),
      ref.watch(regionProvider),
      inside: ref.watch(selectedAreaProvider),
    ));

/// Trips for the current filters that start or end in an area, or all of them.
final tripsInProvider = Provider.family<List<AnonymousTripSummary>, Area?>((ref, area) {
  final region = ref.watch(regionProvider);
  final trips = ref.watch(filteredTripsProvider).value ?? const <AnonymousTripSummary>[];
  return area == null ? trips : [for (final t in trips) if (AreaTrafficBuilder.touches(region, t, area)) t];
});

/// Everything the closest view of an area shows beyond [AreaTraffic].
final areaDetailProvider = Provider.family<({List<HeatCell> heat, MobilitySummary summary}), Area>((ref, area) {
  final region = ref.watch(regionProvider);
  final trips = ref.watch(tripsInProvider(area));
  return (
    heat: AreaTrafficBuilder.heat(trips, region, area),
    summary: MobilityAnalytics(region).summarise(trips),
  );
});

/// Trips by hour for an area or the whole region, and which hours to mark.
/// Covers the whole day whatever the time filter, so the chosen hours can be
/// compared with the rest. With no time chosen, the busiest are marked.
final dayHoursProvider = Provider.family<({List<int> hourly, List<int> marked}), Area?>((ref, area) {
  final day = ref.watch(_wholeDayProvider(area));
  final filter = ref.watch(trafficFilterProvider);
  final chosen = [for (var h = 0; h < 24; h++) if (filter.containsHour(h)) h];
  return (hourly: day.hourly, marked: chosen.length == 24 ? day.peakHours : chosen);
});

final _wholeDayProvider = Provider.family<MobilitySummary, Area?>((ref, area) {
  final region = ref.watch(regionProvider);
  final trips = ref.watch(_datedTripsProvider).value ?? const <AnonymousTripSummary>[];
  return MobilityAnalytics(region).summarise(
    area == null ? trips : [for (final t in trips) if (AreaTrafficBuilder.touches(region, t, area)) t],
  );
});

/// Today at a glance, for the Home page.
final dailyOverviewProvider = Provider<AsyncValue<DailyOverview>>((ref) {
  final now = ref.watch(portalHourProvider);
  final model = ref.watch(congestionModelProvider);
  final region = ref.watch(regionProvider);
  return ref.watch(recentSnapshotProvider).whenData((s) => DailyOverview.build(s.trips, model, now, region));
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
    year = GovSnapshot(trips: DemoData.generate(ref.watch(regionProvider), days: today.difference(from).inDays + 1), receivedAt: today);
  } else {
    if (ref.watch(adminUserProvider).value == null) return (months: const <(DateTime, TravelTotals)>[], truncated: false);
    year = await ref.watch(_readerProvider).load(from: from);
  }
  return (months: monthlyTotals(year.trips, CongestionModel.learn(year.trips)), truncated: year.truncated);
});

/// True while connected, false while the connection is down.
final portalConnectionProvider = StreamProvider<bool>((ref) {
  if (ref.watch(adminDemoModeProvider)) return Stream.value(true);
  return ref.watch(_readerProvider).connection();
});

// Public advisories -------------------------------------------------------

final advisoriesPublisherProvider = Provider<AlertsPublisher?>(
  (ref) => ref.watch(adminDemoModeProvider)
      ? null
      : FirebaseAlertsRepository(ref.watch(portalDatabaseProvider), ref.watch(regionProvider).config),
);

final advisoriesProvider = StreamProvider<List<LocalAlert>>((ref) {
  if (ref.watch(adminDemoModeProvider)) return Stream.value(const []);
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  return FirebaseAlertsRepository(ref.watch(portalDatabaseProvider), ref.watch(regionProvider).config).watch();
});
