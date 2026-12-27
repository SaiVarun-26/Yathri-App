import 'package:flutter/foundation.dart';

import 'anonymous_trip_summary.dart';
import 'area_traffic.dart';
import 'region.dart';
import 'travel_totals.dart';

/// Today at a glance, set against the same hours of yesterday, and the week
/// against the one before.
@immutable
class DailyOverview {
  const DailyOverview({
    required this.today,
    required this.finished,
    required this.yesterday,
    required this.hourlyToday,
    required this.hourlyYesterday,
    required this.peakHour,
    required this.mostCongested,
    required this.lastDays,
    required this.week,
    required this.finishedWeek,
    required this.weekBefore,
  });

  final TravelTotals today;

  /// Today's hours that have ended, and the same hours of yesterday. The hour
  /// in progress is left out, or a few minutes of it would be compared with
  /// the whole of it yesterday.
  final TravelTotals finished;
  final TravelTotals yesterday;

  /// Trips by starting hour. Hours under the privacy minimum are 0.
  final List<int> hourlyToday;
  final List<int> hourlyYesterday;
  final int? peakHour;
  final AreaTraffic? mostCongested;

  /// Trips on each of the last seven days, oldest first, today included.
  final List<(DateTime, int)> lastDays;

  /// Trips in those seven days. 0 when under the privacy minimum.
  final int week;

  /// The same up to the last hour that has ended, and the seven days before
  /// that up to the same hour.
  final int finishedWeek;
  final int weekBefore;

  factory DailyOverview.build(
    List<AnonymousTripSummary> trips,
    CongestionModel model,
    DateTime now,
    Region region, {
    int minGroupSize = 5,
  }) {
    DateTime day(int back) => DateTime(now.year, now.month, now.day - back);
    final byDay = <DateTime, List<AnonymousTripSummary>>{};
    for (final t in trips) {
      final h = t.hourStart;
      byDay.putIfAbsent(DateTime(h.year, h.month, h.day), () => []).add(t);
    }
    final today = byDay[day(0)] ?? const [];
    final yesterday = byDay[day(1)] ?? const [];

    int enough(int n) => n < minGroupSize ? 0 : n;

    List<int> hourly(List<AnonymousTripSummary> list) {
      final out = List<int>.filled(24, 0);
      for (final t in list) {
        out[t.hour]++;
      }
      return out.map(enough).toList();
    }

    final hours = hourly(today);
    var peak = 0;
    for (var h = 1; h < 24; h++) {
      if (hours[h] > hours[peak]) peak = h;
    }

    AreaTraffic? worst;
    for (final d in AreaTrafficBuilder.build(today, model, region, minGroupSize: minGroupSize)) {
      final delay = d.delay;
      if (delay != null && delay > (worst?.delay ?? 0)) worst = d;
    }

    TravelTotals ended(List<AnonymousTripSummary> list) =>
        TravelTotals.of([for (final t in list) if (t.hour < now.hour) t], model, minGroupSize: minGroupSize);

    // Trips on the seven days ending [back] days ago. If [ended], the last of
    // them counts only up to the current hour.
    int weekTo(int back, {required bool ended}) {
      var n = ended
          ? (byDay[day(back)] ?? const []).where((t) => t.hour < now.hour).length
          : byDay[day(back)]?.length ?? 0;
      for (var d = back + 1; d < back + 7; d++) {
        n += byDay[day(d)]?.length ?? 0;
      }
      return enough(n);
    }

    return DailyOverview(
      today: TravelTotals.of(today, model, minGroupSize: minGroupSize),
      finished: ended(today),
      yesterday: ended(yesterday),
      hourlyToday: hours,
      hourlyYesterday: hourly(yesterday),
      peakHour: hours[peak] == 0 ? null : peak,
      mostCongested: worst,
      lastDays: [
        for (var back = 6; back >= 0; back--)
          (day(back), enough(byDay[day(back)]?.length ?? 0)),
      ],
      week: weekTo(0, ended: false),
      finishedWeek: weekTo(0, ended: true),
      weekBefore: weekTo(7, ended: true),
    );
  }
}

/// Totals for each calendar month, oldest first. Quiet months are left out.
List<(DateTime, TravelTotals)> monthlyTotals(List<AnonymousTripSummary> trips, CongestionModel model) {
  final byMonth = <DateTime, List<AnonymousTripSummary>>{};
  for (final t in trips) {
    byMonth.putIfAbsent(DateTime(t.hourStart.year, t.hourStart.month), () => []).add(t);
  }
  return [
    for (final e in byMonth.entries)
      if (TravelTotals.of(e.value, model) case final totals when totals.hasData) (e.key, totals),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
}
