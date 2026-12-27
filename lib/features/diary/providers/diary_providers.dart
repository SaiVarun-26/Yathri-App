import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../analytics/providers/analytics_providers.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../places/providers/places_providers.dart';
import '../../trips/domain/trip.dart';
import '../../trips/providers/trip_providers.dart';
import '../domain/diary_filter.dart';
import '../domain/diary_page.dart';

class DiaryFilterNotifier extends Notifier<DiaryFilter> {
  @override
  DiaryFilter build() => const DiaryFilter();

  void select(DiaryFilterKind kind) => state = DiaryFilter(kind: kind);

  void selectDates(DateTime from, DateTime to) => state = DiaryFilter(
    kind: DiaryFilterKind.custom,
    customFrom: from,
    customTo: to,
  );
}

final diaryFilterProvider = NotifierProvider<DiaryFilterNotifier, DiaryFilter>(
  DiaryFilterNotifier.new,
);

/// Free-text search over place names and transport modes.
class DiaryQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query;
  void clear() => state = '';
}

final diaryQueryProvider = NotifierProvider<DiaryQueryNotifier, String>(
  DiaryQueryNotifier.new,
);

/// Trips matching the chosen dates and search. All trips are kept on the
/// phone, so earlier months are always available.
final diaryTripsProvider = Provider<List<Trip>>((ref) {
  final filtered = ref
      .watch(diaryFilterProvider)
      .apply(ref.watch(tripListProvider), ref.watch(dayProvider));
  final query = ref.watch(diaryQueryProvider).trim().toLowerCase();
  if (query.isEmpty) return filtered;
  final namer = ref.watch(placeNamerProvider);
  return filtered.where((t) {
    if (t.mode.label.toLowerCase().contains(query)) return true;
    if (namer.name(t.originZone).toLowerCase().contains(query)) return true;
    return namer.name(t.destinationZone).toLowerCase().contains(query);
  }).toList();
});

/// The same trips, laid out by month and day.
final diaryPageProvider = Provider<List<DiaryEntry>>(
  (ref) => DiaryEntry.of(ref.watch(diaryTripsProvider), ref.watch(fuelProfileValueProvider)),
);
