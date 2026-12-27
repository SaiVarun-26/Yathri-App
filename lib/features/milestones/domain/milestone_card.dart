import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/formatters.dart';
import '../../analytics/domain/period_stats.dart';
import '../../analytics/domain/travel_analytics.dart';
import '../../fuel/domain/fuel_profile.dart';
import '../../rewards/domain/rewards.dart';
import '../../trips/domain/transport_mode.dart';
import '../../trips/domain/trip.dart';

enum MilestoneScope { trip, weekly, monthly }

@immutable
class MilestoneCard {
  const MilestoneCard({
    required this.id,
    required this.scope,
    required this.title,
    required this.period,
    required this.distanceKm,
    required this.duration,
    required this.mode,
    required this.moneySavedInr,
    required this.ecoPoints,
  });

  final String id;
  final MilestoneScope scope;
  final String title;
  final String period;
  final double distanceKm;
  final Duration duration;
  final TransportMode? mode;
  final double moneySavedInr;
  final int ecoPoints;

  bool get savedMoney => moneySavedInr >= 1;

  String get shareText {
    final gains = [
      if (savedMoney) 'Saved ${Fmt.rupees(moneySavedInr)}',
      if (ecoPoints > 0) '$ecoPoints eco points',
    ].join(' · ');
    return 'FlowAtlas · $title\n${distanceKm.toStringAsFixed(1)} km · ${_fmt(duration)}'
        '${mode != null ? ' · ${mode!.label}' : ''}\n'
        '${gains.isEmpty ? '' : '$gains\n'}#FlowAtlas';
  }

  static String _fmt(Duration d) =>
      d.inHours > 0 ? '${d.inHours} h ${d.inMinutes % 60} min' : '${d.inMinutes} min';
}

abstract final class MilestoneGenerator {
  static MilestoneCard forTrip(Trip t, FuelProfile profile) => MilestoneCard(
        id: 'trip-${t.id}',
        scope: MilestoneScope.trip,
        title: t.mode.isGreen ? 'A greener journey' : 'Journey complete',
        period: DateFormat('d MMM, h:mm a').format(t.startTime),
        distanceKm: t.distanceKm,
        duration: t.duration,
        mode: t.mode,
        moneySavedInr: TravelAnalytics.savedVersusCar([t], profile),
        ecoPoints: RewardsEngine.pointsForTrip(t),
      );

  static MilestoneCard? weekly(List<Trip> trips, DateTime now, FuelProfile profile) {
    final start = DateRanges.startOfWeek(now);
    final week = DateRanges.within(trips, start, start.add(const Duration(days: 7))).toList();
    if (week.isEmpty) return null;
    final s = PeriodStats.of(week);
    return MilestoneCard(
      id: 'week-${start.toIso8601String()}',
      scope: MilestoneScope.weekly,
      title: 'Your week in motion',
      period: 'Week of ${DateFormat('d MMM').format(start)}',
      distanceKm: s.distanceKm,
      duration: s.duration,
      mode: s.dominantMode,
      moneySavedInr: TravelAnalytics.savedVersusCar(week, profile),
      ecoPoints: week.fold(0, (a, t) => a + RewardsEngine.pointsForTrip(t)),
    );
  }

}
