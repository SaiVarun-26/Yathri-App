import 'package:flutter/foundation.dart';

import '../../fuel/domain/fuel_profile.dart';
import '../../places/domain/place_book.dart';
import '../../trips/domain/trip.dart';
import 'eco_score.dart';
import 'period_stats.dart';
import 'traffic_analyzer.dart';
import 'travel_analytics.dart';

/// Everything the Home screen shows: today, yesterday, this week, the same
/// part of last week, this month, fuel, and the few daily facts worth acting
/// on. Built once per change so the widgets stay dumb.
@immutable
class HomeSummary {
  const HomeSummary({
    required this.today,
    required this.yesterday,
    required this.week,
    required this.lastWeek,
    required this.month,
    required this.fuel,
    required this.avgDailyTravel,
    required this.trafficToday,
    required this.longestTripToday,
    required this.mostVisitedPlace,
    required this.ecoScoreToday,
    required this.moneyThisMonth,
    required this.streakDays,
  });

  final PeriodStats today;

  /// Yesterday up to the same time, so a morning is not set against a whole
  /// day.
  final PeriodStats yesterday;
  final PeriodStats week;

  /// Last week, counted only up to the same point, so a Tuesday is compared
  /// with a Tuesday.
  final PeriodStats lastWeek;
  final PeriodStats month;
  final FuelSummary fuel;

  /// Average time on the move on days this month that had any travel.
  final Duration avgDailyTravel;

  /// Time spent crawling in road traffic today.
  final Duration trafficToday;

  final Trip? longestTripToday;

  /// The place visited most often in the last 30 days, if there is a clear one.
  final String? mostVisitedPlace;

  /// 0..100, null when there was not enough travel today to judge.
  final int? ecoScoreToday;

  /// Fuel plus fares spent this month, from the user's own figures.
  final double moneyThisMonth;

  /// Consecutive days without a private motor vehicle.
  final int streakDays;

  /// Change in distance against yesterday, or null when there is nothing to
  /// compare with.
  double? get dayTrend => yesterday.distanceKm < 0.5
      ? null
      : today.distanceKm / yesterday.distanceKm - 1;

  /// Change in distance against the same part of last week.
  double? get weekTrend => lastWeek.distanceKm < 0.5
      ? null
      : week.distanceKm / lastWeek.distanceKm - 1;

  factory HomeSummary.build(
    List<Trip> trips,
    FuelProfile profile,
    DateTime now, {
    PlaceNamer namer = const PlaceNamer(),
    int streakDays = 0,
  }) {
    final dayStart = DateRanges.startOfDay(now);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final weekStart = DateRanges.startOfWeek(now);
    final monthStart = DateRanges.startOfMonth(now);
    final monthEnd = DateTime(now.year, now.month + 1);

    final todayTrips = DateRanges.within(trips, dayStart, dayEnd).toList();
    final yesterdayTrips = DateRanges.within(
      trips,
      dayStart.subtract(const Duration(days: 1)),
      now.subtract(const Duration(days: 1)),
    ).toList();
    final monthTrips = DateRanges.within(trips, monthStart, monthEnd).toList();
    final activeDays = {
      for (final t in monthTrips) DateRanges.startOfDay(t.startTime),
    }.length;
    final monthStats = PeriodStats.of(monthTrips);

    final elapsedWeek = now.difference(weekStart);
    final lastWeekStart = weekStart.subtract(const Duration(days: 7));
    var lastWeekEnd = lastWeekStart.add(elapsedWeek);
    if (lastWeekEnd.isAfter(weekStart)) lastWeekEnd = weekStart;

    final recentStart = now.subtract(const Duration(days: 30));
    final visits = TravelAnalytics.visitsOf(
      DateRanges.within(
        trips,
        recentStart,
        now.add(const Duration(days: 1)),
      ).toList(),
      namer,
    );

    Trip? longest;
    for (final t in todayTrips) {
      if (longest == null || t.distanceMeters > longest.distanceMeters) {
        longest = t;
      }
    }

    return HomeSummary(
      today: PeriodStats.of(todayTrips),
      yesterday: PeriodStats.of(yesterdayTrips),
      week: PeriodStats.of(
        DateRanges.within(
          trips,
          weekStart,
          weekStart.add(const Duration(days: 7)),
        ),
      ),
      lastWeek: PeriodStats.of(
        DateRanges.within(trips, lastWeekStart, lastWeekEnd),
      ),
      month: monthStats,
      fuel: FuelSummary.of(trips, profile, now),
      avgDailyTravel: activeDays == 0
          ? Duration.zero
          : Duration(
              seconds: (monthStats.duration.inSeconds / activeDays).round(),
            ),
      trafficToday: TrafficAnalyzer.stuckTime(todayTrips),
      longestTripToday: longest,
      mostVisitedPlace: visits.isEmpty || visits.first.visits < 2 ? null : visits.first.name,
      ecoScoreToday: EcoScore.of(todayTrips),
      moneyThisMonth: FuelCalculator.totalCost(monthTrips, profile),
      streakDays: streakDays,
    );
  }
}
