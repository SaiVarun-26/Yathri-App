import '../../analytics/domain/period_stats.dart';
import '../../fuel/domain/fuel_profile.dart';
import '../../trips/domain/trip.dart';

/// One entry of the diary: the name of a month, or a day with its trips.
sealed class DiaryEntry {
  const DiaryEntry();

  /// Newest first. Months are named only when there is more than one.
  static List<DiaryEntry> of(List<Trip> trips, FuelProfile profile) {
    final days = <DateTime, List<Trip>>{};
    final months = <DateTime, List<Trip>>{};
    for (final t in trips) {
      days.putIfAbsent(DateRanges.startOfDay(t.startTime), () => []).add(t);
      months.putIfAbsent(DateRanges.startOfMonth(t.startTime), () => []).add(t);
    }
    double km(List<Trip> list) => list.fold(0, (a, t) => a + t.distanceKm);

    final out = <DiaryEntry>[];
    DateTime? named;
    for (final day in days.keys.toList()..sort((a, b) => b.compareTo(a))) {
      final month = DateRanges.startOfMonth(day);
      if (months.length > 1 && month != named) {
        named = month;
        final all = months[month]!;
        out.add(DiaryMonth(month, all.length, km(all), all.fold(0, (a, t) => a + FuelCalculator.tripCost(t, profile))));
      }
      out.add(DiaryDay(day, days[day]!, km(days[day]!)));
    }
    return out;
  }
}

class DiaryMonth extends DiaryEntry {
  const DiaryMonth(this.month, this.trips, this.km, this.cost);
  final DateTime month;
  final int trips;
  final double km;
  final double cost;
}

class DiaryDay extends DiaryEntry {
  const DiaryDay(this.day, this.trips, this.km);
  final DateTime day;
  final List<Trip> trips;
  final double km;
}
