import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/india_time.dart';
import '../../alerts/data/firebase_alerts_repository.dart';
import '../../alerts/domain/local_alert.dart';
import '../data/demo_data.dart';
import '../data/gov_trip_reader.dart';
import '../domain/anonymous_trip_summary.dart';
import '../domain/city_traffic.dart';
import '../domain/mobility_analytics.dart';
import '../domain/tamil_nadu.dart';
import '../domain/traffic_filter.dart';

/// True when the portal is showing synthetic data instead of the backend.
final adminDemoModeProvider = Provider<bool>((ref) => false);

/// The signed-in officer. Data providers watch this, so signing in as someone
/// else always starts a fresh read instead of keeping the previous result.
final adminUserProvider = StreamProvider<User?>((ref) {
  if (ref.watch(adminDemoModeProvider)) return Stream.value(null);
  return FirebaseAuth.instance.authStateChanges();
});

class TrafficFilterNotifier extends Notifier<TrafficFilter> {
  @override
  TrafficFilter build() => const TrafficFilter();

  void setDayPart(DayPart part) => state = state.copyWith(dayPart: part);
  void setDayKind(DayKind kind) => state = state.copyWith(dayKind: kind);
  void setWindow(DateWindow window) => state = state.withWindow(window);
  void setCustomDates(DateTime from, DateTime to) =>
      state = state.withWindow(DateWindow.custom, from: from, to: to);
}

final trafficFilterProvider =
    NotifierProvider<TrafficFilterNotifier, TrafficFilter>(TrafficFilterNotifier.new);

/// The city the map is zoomed into. Null shows the whole state.
class SelectedCityNotifier extends Notifier<City?> {
  @override
  City? build() => null;

  void select(City? city) => state = city;
}

final selectedCityProvider =
    NotifierProvider<SelectedCityNotifier, City?>(SelectedCityNotifier.new);

/// Which dates to load. Presets always load the same 30 days, so only a
/// custom range goes back to the server.
final _loadRangeProvider = Provider<(DateTime, DateTime?)>((ref) {
  final custom = ref.watch(trafficFilterProvider.select(
    (f) => f.window == DateWindow.custom ? (f.customFrom, f.customTo) : (null, null),
  ));
  final now = IndiaTime.now();
  final (from, to) = custom;
  if (from == null || to == null) return (const TrafficFilter().range(now).$1, null);
  final (start, end) =
      const TrafficFilter().withWindow(DateWindow.custom, from: from, to: to).range(now);
  return (start, end);
});

final adminSnapshotProvider = StreamProvider<GovSnapshot>((ref) {
  if (ref.watch(adminDemoModeProvider)) {
    return Stream.value(GovSnapshot(trips: DemoData.generate(), receivedAt: DateTime.now()));
  }
  if (ref.watch(adminUserProvider).value == null) return const Stream.empty();
  final (from, to) = ref.watch(_loadRangeProvider);
  return GovTripReader(FirebaseDatabase.instance).watch(from: from, to: to);
});

/// Every trip loaded, before the time filters.
final adminTripsProvider = Provider<AsyncValue<List<AnonymousTripSummary>>>(
  (ref) => ref.watch(adminSnapshotProvider).whenData((s) => s.trips),
);

/// Trips that match the time filters.
final filteredTripsProvider = Provider<AsyncValue<List<AnonymousTripSummary>>>((ref) {
  final filter = ref.watch(trafficFilterProvider);
  return ref.watch(adminTripsProvider).whenData((t) => filter.apply(t, IndiaTime.now()));
});

final mobilitySummaryProvider = Provider<AsyncValue<MobilitySummary>>((ref) {
  return ref.watch(filteredTripsProvider).whenData((trips) => const MobilityAnalytics().summarise(trips));
});

/// Clear-road speeds, learned from every loaded trip so that filtering to a
/// rush hour is still compared with free-flowing roads.
final congestionModelProvider = Provider<CongestionModel>(
  (ref) => CongestionModel.learn(ref.watch(adminTripsProvider).value ?? const []),
);

/// Every city's figures for the current filters, busiest first.
final cityTrafficProvider = Provider<List<CityTraffic>>(
  (ref) => CityTrafficBuilder.build(
    ref.watch(filteredTripsProvider).value ?? const [],
    ref.watch(congestionModelProvider),
  ),
);

/// Everything the city view shows beyond [CityTraffic].
final cityDetailProvider =
    Provider.family<({List<HeatCell> heat, MobilitySummary summary}), City>((ref, city) {
  final trips = ref.watch(filteredTripsProvider).value ?? const <AnonymousTripSummary>[];
  final local = trips.where((t) => CityTrafficBuilder.touches(t, city)).toList();
  return (
    heat: CityTrafficBuilder.heat(local, city),
    summary: const MobilityAnalytics().summarise(local),
  );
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
