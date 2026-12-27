import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alerts/data/firebase_alerts_repository.dart';
import '../../alerts/domain/local_alert.dart';
import '../data/demo_data.dart';
import '../data/gov_trip_reader.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/area_traffic.dart';
import '../domain/area_trend.dart';
import '../domain/daily_overview.dart';
import '../domain/data_source.dart';
import '../domain/incoming_trip.dart';
import '../domain/mobility_analytics.dart';
import '../domain/officer.dart';
import '../domain/region.dart';
import '../domain/traffic_filter.dart';
import '../domain/travel_totals.dart';

/// The client this dashboard is for: its geography, labels, clock and data
/// path. Set once, from the signed-in account's claims, for as long as the
/// dashboard is open. Everything below reads from it.
final regionProvider = Provider<Region>((ref) => throw StateError('Open the dashboard with a region'));

/// The signed-in officer. Set from the account's claims, like the region.
final officerProvider = Provider<Officer>((ref) => throw StateError('Open the dashboard with an officer'));

/// What the dashboard opens on.
final startSourceProvider = Provider<DataSource>((ref) => DataSource.initial);

/// Live or sample data, as chosen with the switch at the top of the dashboard.
final dataSourceProvider = NotifierProvider<DataSourceNotifier, DataSource>(DataSourceNotifier.new);

class DataSourceNotifier extends Notifier<DataSource> {
  @override
  DataSource build() => ref.watch(startSourceProvider);

  void choose(DataSource source) => state = source;
}

/// True when the portal is showing synthetic data instead of the backend.
///
/// Each source has providers of its own, and the ones below pick between them.
/// So a figure is never made from both, and nothing of one is left on screen
/// while the other loads. The live ones close their listeners as soon as they
/// are not used, so sample data reads nothing from Firebase.
final adminDemoModeProvider = Provider<bool>((ref) => ref.watch(dataSourceProvider) == DataSource.sample);

/// The database behind the portal.
final portalDatabaseProvider = Provider<FirebaseDatabase>((ref) => FirebaseDatabase.instance);

final portalAuthProvider = Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);

/// The signed-in account. Data providers watch this, so signing in as someone
/// else always starts a fresh read instead of keeping the previous result.
final adminUserProvider =
    StreamProvider.autoDispose<User?>((ref) => ref.watch(portalAuthProvider).authStateChanges());

/// The moment the sample ends. Fixed while the dashboard is open, so the
/// sample's trips and its "today" always agree.
final _sampleNowProvider = Provider<DateTime>((ref) => DemoData.now(ref.watch(regionProvider).config.clock));

/// Local time in the region, to the hour. A portal left open on a wall must roll over to a
/// new "today" by itself, even if no trip arrives at midnight.
final portalHourProvider = NotifierProvider<PortalHour, DateTime>(PortalHour.new);

class PortalHour extends Notifier<DateTime> {
  @override
  DateTime build() {
    final clock = ref.watch(regionProvider).config.clock;
    if (ref.watch(adminDemoModeProvider)) return _toHour(ref.watch(_sampleNowProvider));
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

final _sampleTripsProvider = Provider<GovSnapshot>((ref) => GovSnapshot(
      trips: DemoData.generate(ref.watch(regionProvider), now: ref.watch(_sampleNowProvider)),
      receivedAt: DateTime.now(),
    ));

final _readerProvider = Provider.autoDispose<GovTripReader>(
  (ref) => GovTripReader(ref.watch(portalDatabaseProvider), ref.watch(regionProvider)),
);

final _arrivalsProvider = Provider.autoDispose<ArrivalLog>((ref) => ArrivalLog());

final _todayProvider = Provider<DateTime>(
  (ref) => ref.watch(portalHourProvider.select((h) => DateTime(h.year, h.month, h.day))),
);

/// The first day of [recentSnapshotProvider].
final _recentFromProvider = Provider<DateTime>((ref) => const TrafficFilter().range(ref.watch(_todayProvider)).$1);

final _liveTripsProvider = StreamProvider.autoDispose<GovSnapshot>((ref) {
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  return ref
      .watch(_readerProvider)
      .watch(from: ref.watch(_recentFromProvider), arrivals: ref.watch(_arrivalsProvider));
});

/// The last 30 days, always live. Every preset and the Home page read this, so
/// switching between them is instant.
final recentSnapshotProvider = Provider<AsyncValue<GovSnapshot>>((ref) => ref.watch(adminDemoModeProvider)
    ? AsyncData(ref.watch(_sampleTripsProvider))
    : ref.watch(_liveTripsProvider));

/// Live trips for a custom range of dates, which may be older than 30 days.
final _liveRangeProvider = StreamProvider.autoDispose.family<GovSnapshot, (DateTime, DateTime)>((ref, dates) {
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  return ref.watch(_readerProvider).watch(from: dates.$1, to: dates.$2);
});

/// Whether the database holds any trip of this region, however old.
final _anyTripProvider = FutureProvider.autoDispose<bool>((ref) => ref.watch(_readerProvider).hasAny());

/// True when the region has never received a trip. Null until that is known.
final noTripsYetProvider = Provider<bool?>((ref) {
  if (ref.watch(adminDemoModeProvider)) return false;
  final recent = ref.watch(recentSnapshotProvider.select((s) => s.value?.trips.isEmpty));
  if (recent != true) return recent;
  final any = ref.watch(_anyTripProvider);
  return any.hasError ? false : any.value == null ? null : !any.value!;
});

/// Reads the live trips again.
void reloadTrips(WidgetRef ref) => ref
  ..invalidate(_liveTripsProvider)
  ..invalidate(_liveRangeProvider)
  ..invalidate(_anyTripProvider);

/// The trips behind the current filter.
final adminSnapshotProvider = Provider<AsyncValue<GovSnapshot>>((ref) {
  final (from, to) = ref.watch(trafficFilterProvider.select(
    (f) => f.window == DateWindow.custom ? (f.customFrom, f.customTo) : (null, null),
  ));
  if (from == null || to == null || ref.watch(adminDemoModeProvider)) return ref.watch(recentSnapshotProvider);
  final dates = const TrafficFilter().withWindow(DateWindow.custom, from: from, to: to).range(from);
  return ref.watch(_liveRangeProvider(dates));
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

/// Trips so far today, whatever the filter.
final _tripsTodayProvider = Provider<List<AnonymousTripSummary>>((ref) => const TrafficFilter(window: DateWindow.today)
    .apply(ref.watch(recentSnapshotProvider).value?.trips ?? const [], ref.watch(portalHourProvider)));

/// Figures for today for the areas on one level, whatever the filter, busiest
/// first.
final areaTodayTrafficProvider = Provider.family<List<AreaTraffic>, int>((ref, level) {
  final region = ref.watch(regionProvider);
  return AreaTrafficBuilder.build(
    ref.watch(_tripsTodayProvider),
    ref.watch(congestionModelProvider),
    region,
    areas: [for (final a in region.areas) if (a.level == level) a],
  );
});

/// Trips today for the areas on one level, whatever the filter. 0 when under
/// the minimum.
final areaTodayProvider = Provider.family<Map<Area, int>, int>(
  (ref, level) => {for (final a in ref.watch(areaTodayTrafficProvider(level))) a.area: a.trips},
);

/// The last seven days of one area, whatever the filter.
final areaTrendProvider = Provider.autoDispose.family<AreaTrend, Area>((ref, area) => AreaTrend.of(
      ref.watch(recentSnapshotProvider).value?.trips ?? const [],
      ref.watch(regionProvider),
      area,
      ref.watch(portalHourProvider),
    ));

/// How many 1 km zones the heatmap counts as one when the whole region is in
/// view.
const wideBlock = 10;

/// Where trips start and end, for the heatmap: today's trips, whatever the
/// filter.
final heatTodayProvider = Provider<List<HeatCell>>(
  (ref) => AreaTrafficBuilder.heat(ref.watch(_tripsTodayProvider), ref.watch(regionProvider), null, block: wideBlock),
);

/// The same as [wideBlock] for the open area: single zones at the closest
/// view.
final heatBlockProvider = Provider<int>((ref) {
  final open = ref.watch(selectedAreaProvider);
  if (open == null) return wideBlock;
  return ref.watch(regionProvider).childrenOf(open).isEmpty ? 1 : wideBlock ~/ 2;
});

/// The same for the current filters, inside the open area.
final heatProvider = Provider<List<HeatCell>>((ref) => AreaTrafficBuilder.heat(
      ref.watch(filteredTripsProvider).value ?? const [],
      ref.watch(regionProvider),
      ref.watch(selectedAreaProvider),
      block: ref.watch(heatBlockProvider),
    ));

/// How finely the time filter cuts the day: into hours, parts or not at all.
/// Playing through the hours does not change it, so the scales below are not
/// worked out again for each.
final _timeStepProvider = Provider<TrafficFilter>((ref) => ref.watch(trafficFilterProvider.select((f) => f.hour != null
    ? const TrafficFilter(hour: 0)
    : TrafficFilter(dayPart: f.dayPart == DayPart.all ? DayPart.all : DayPart.morning))));

/// What the strongest colour of [heatProvider] stands for, in trips.
final heatScaleProvider = Provider<int>((ref) => AreaTrafficBuilder.busiest(
      ref.watch(_datedTripsProvider).value ?? const [],
      ref.watch(_timeStepProvider),
      ref.watch(regionProvider),
      inside: ref.watch(selectedAreaProvider),
      block: ref.watch(heatBlockProvider),
    ));

/// Trips by hour for each of the smallest areas on the chosen dates, whatever
/// the time filter. Hours under the minimum are 0.
final areaHoursProvider = Provider<Map<Area, List<int>>>((ref) {
  final region = ref.watch(regionProvider);
  final hours = {for (final a in region.smallest) a: List<int>.filled(24, 0)};
  for (final t in ref.watch(_datedTripsProvider).value ?? const <AnonymousTripSummary>[]) {
    for (final area in {?region.of(t.originZone), ?region.of(t.destinationZone)}) {
      hours[area]![t.hour]++;
    }
  }
  return {
    for (final MapEntry(key: area, value: list) in hours.entries) area: [for (final n in list) n < 5 ? 0 : n],
  };
});

/// What the strongest colour on the map stands for, in trips.
final mapScaleProvider = Provider<int>((ref) => AreaTrafficBuilder.busiest(
      ref.watch(_datedTripsProvider).value ?? const [],
      ref.watch(_timeStepProvider),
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

typedef MonthlyTrend = ({List<(DateTime, TravelTotals)> months, bool truncated});

/// The first of the last twelve months.
final _trendFromProvider = Provider<DateTime>((ref) {
  final today = ref.watch(_todayProvider);
  return DateTime(today.year, today.month - 11);
});

/// Live trips of the last twelve months from before [recentSnapshotProvider]
/// begins. Read once, as they no longer change.
final earlierTripsProvider = FutureProvider.autoDispose<GovSnapshot>((ref) async {
  if (ref.watch(adminUserProvider).value == null) return GovSnapshot(trips: const [], receivedAt: DateTime.now());
  return ref.watch(_readerProvider).load(from: ref.watch(_trendFromProvider), to: ref.watch(_recentFromProvider));
});

final _sampleTrendProvider = Provider<MonthlyTrend>((ref) {
  final now = ref.watch(_sampleNowProvider);
  final days = now.difference(ref.watch(_trendFromProvider)).inDays + 1;
  final trips = DemoData.generate(ref.watch(regionProvider), days: days, now: now);
  return (months: monthlyTotals(trips, CongestionModel.learn(trips)), truncated: false);
});

/// The last twelve months. The latest of them grow as trips arrive.
final monthlyTrendProvider = Provider.autoDispose<AsyncValue<MonthlyTrend>>((ref) {
  if (ref.watch(adminDemoModeProvider)) return AsyncData(ref.watch(_sampleTrendProvider));
  final recent = ref.watch(recentSnapshotProvider).value;
  if (recent == null) return const AsyncLoading();
  return ref.watch(earlierTripsProvider).whenData((earlier) {
    final trips = [...earlier.trips, ...recent.trips];
    return (
      months: monthlyTotals(trips, CongestionModel.learn(trips)),
      truncated: earlier.truncated || recent.truncated,
    );
  });
});

final _linkProvider = StreamProvider.autoDispose<DatabaseLink>((ref) => ref.watch(_readerProvider).link());

/// What the live feed is doing, from the database's own connection state and
/// what it has answered. Null while showing sample data.
final liveStatusProvider = Provider<LiveStatus?>((ref) {
  if (ref.watch(adminDemoModeProvider)) return null;
  final link = ref.watch(_linkProvider).value ?? DatabaseLink.connecting;
  if (link == DatabaseLink.offline) return LiveStatus.offline;
  if (ref.watch(recentSnapshotProvider.select((s) => s.hasError))) return LiveStatus.refused;
  if (link == DatabaseLink.connecting) return LiveStatus.connecting;
  return switch (ref.watch(noTripsYetProvider)) {
    null => LiveStatus.connecting,
    true => LiveStatus.waiting,
    false => LiveStatus.connected,
  };
});

// Public advisories -------------------------------------------------------

/// Null when viewing sample data, or when the officer may only read notices.
final advisoriesPublisherProvider = Provider<AlertsPublisher?>(
  (ref) => ref.watch(adminDemoModeProvider) || !ref.watch(officerProvider).can(Permission.advisoriesWrite)
      ? null
      : FirebaseAlertsRepository(ref.watch(portalDatabaseProvider), ref.watch(regionProvider).config),
);

final _liveAdvisoriesProvider = StreamProvider.autoDispose<List<LocalAlert>>((ref) {
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  return FirebaseAlertsRepository(ref.watch(portalDatabaseProvider), ref.watch(regionProvider).config).watch();
});

final advisoriesProvider = Provider.autoDispose<AsyncValue<List<LocalAlert>>>((ref) =>
    ref.watch(adminDemoModeProvider) ? const AsyncData([]) : ref.watch(_liveAdvisoriesProvider));
