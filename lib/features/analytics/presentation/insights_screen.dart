import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/soft_card.dart';
import '../../fuel/presentation/fuel_cost_card.dart';
import '../../reports/presentation/report_screen.dart';
import '../../trips/providers/trip_providers.dart';
import '../domain/travel_analytics.dart';
import '../providers/analytics_providers.dart';

/// Plain-language cards. Each answers one question: how much did I travel,
/// what did it cost, what are my habits, what is worth knowing.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final hasAnyTrips = ref.watch(tripListProvider).isNotEmpty;
    final period = ref.watch(insightPeriodProvider);
    final a = ref.watch(travelAnalyticsProvider);

    final title = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text('Insights', style: theme.textTheme.displaySmall),
    );

    if (!hasAnyTrips) {
      return SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            title,
            const SizedBox(height: 60),
            const EmptyState(
              icon: Icons.insights_rounded,
              title: 'Your insights start with your first trip',
              message: 'Distance, fuel cost, habits and tips appear here as trips are recorded.',
            ),
          ],
        ),
      );
    }

    final o = a.overview;
    final b = a.behaviour;

    return SafeArea(
      child: ListView(
        key: const PageStorageKey('insights'),
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          title,
          const SizedBox(height: 16),
          SegmentedButton<InsightPeriod>(
            showSelectedIcon: false,
            segments: [
              for (final p in InsightPeriod.values)
                ButtonSegment(
                  value: p,
                  // Shrinks rather than breaking inside the button.
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(p.label, maxLines: 1),
                  ),
                ),
            ],
            selected: {period},
            onSelectionChanged: (s) =>
                ref.read(insightPeriodProvider.notifier).select(s.first),
          ),

          const SectionHeader('Travel overview'),
          if (!a.hasData)
            _NoTrips(period: period)
          else
            SoftCard(
              child: StatGrid(
                tiles: [
                  (Fmt.km(o.distanceKm), 'Total distance'),
                  ('${o.tripCount}', 'Total trips'),
                  (Fmt.duration(o.travelTime), 'Total travel time'),
                  (
                    o.avgSpeedKmh == 0 ? '–' : Fmt.kmh(o.avgSpeedKmh),
                    'Average speed',
                  ),
                  (o.favouriteMode?.mode.label ?? '–', 'Favourite transport'),
                ],
              ),
            ),
          if (a.hasData &&
              a.previousTripCount > 0 &&
              a.distanceChange != null) ...[
            const SizedBox(height: 14),
            _ComparisonCard(analytics: a),
          ],

          const SectionHeader('Money'),
          const FuelCostCard(),

          if (a.hasData) ...[
            const SectionHeader('Travel behaviour'),
            SoftCard(
              child: StatGrid(
                tiles: [
                  (b.mostVisited?.name ?? 'Not yet', 'Most visited place'),
                  (
                    b.longestTrip == null
                        ? '–'
                        : Fmt.km(b.longestTrip!.distanceKm),
                    'Longest trip',
                  ),
                  (
                    b.shortestTrip == null
                        ? '–'
                        : Fmt.km(b.shortestTrip!.distanceKm),
                    'Shortest trip',
                  ),
                  (
                    b.avgCommuteMinutes == null
                        ? 'Still learning'
                        : '${b.avgCommuteMinutes!.round()} min',
                    'Average commute',
                  ),
                  (
                    b.mostActiveWeekday == null
                        ? 'Not yet'
                        : TravelAnalytics.weekdayName(b.mostActiveWeekday!),
                    'Most active day',
                  ),
                  (
                    b.mostActiveHour == null
                        ? 'Not yet'
                        : TravelAnalytics.hourLabel(b.mostActiveHour!),
                    'Most active hour',
                  ),
                ],
              ),
            ),
            if (a.peakHour != null) ...[
              const SectionHeader('When you travel'),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _HourBars(counts: a.hourlyTrips, peakHour: a.peakHour!),
                    const SizedBox(height: 14),
                    Text(
                      'You start the most trips between '
                      '${TravelAnalytics.hourLabel(a.peakHour!)} and '
                      '${TravelAnalytics.hourLabel(a.peakHour! + 1)}.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'That is when roads are busiest for you, so leaving a little earlier can save time.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
            if (a.weekdayTrips + a.weekendTrips > 0) ...[
              const SectionHeader('Your week'),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _SplitColumn(
                            title: 'Monday to Friday',
                            trips: a.weekdayTrips,
                            km: a.weekdayKm,
                          ),
                        ),
                        Container(width: 1, height: 56, color: AppColors.line),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _SplitColumn(
                            title: 'Saturday and Sunday',
                            trips: a.weekendTrips,
                            km: a.weekendKm,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(_weekSplitText(a), style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
            if (a.routes.isNotEmpty) ...[
              const SectionHeader('Frequent routes'),
              SoftCard(
                child: Column(
                  children: [
                    for (var i = 0; i < a.routes.length; i++) ...[
                      if (i > 0) const Divider(height: 22),
                      _RouteRow(route: a.routes[i]),
                    ],
                  ],
                ),
              ),
            ],
            if (a.sentences.isNotEmpty) ...[
              const SectionHeader('In plain words'),
              SoftCard(
                child: Column(
                  children: [
                    for (var i = 0; i < a.sentences.length; i++) ...[
                      if (i > 0) const Divider(height: 24),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              size: 18,
                              color: AppColors.gold,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              a.sentences[i],
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],

          const SizedBox(height: 20),
          SoftCard(
            padding: const EdgeInsets.all(16),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ReportScreen()),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_stories_rounded, color: AppColors.forest),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Monthly and yearly report',
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        'A summary you can share as a picture.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.inkMuted,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Compared with last week/month" in one line, with a trend arrow.
class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({required this.analytics});
  final TravelAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final change = analytics.distanceChange!;
    final pct = (change.abs() * 100).round();
    final last = analytics.period == InsightPeriod.week
        ? 'last week'
        : 'last month';
    final direction = pct < 5
        ? 'about the same as'
        : change > 0
        ? '$pct% more than'
        : '$pct% less than';
    final colour = pct < 5
        ? AppColors.inkMuted
        : change > 0
        ? AppColors.terracotta
        : AppColors.forest;
    return SoftCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(
            pct < 5
                ? Icons.trending_flat_rounded
                : change > 0
                ? Icons.trending_up_rounded
                : Icons.trending_down_rounded,
            color: colour,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'You travelled $direction $last, up to the same day.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  '${analytics.overview.tripCount} trips now, ${analytics.previousTripCount} in the same span before.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The two halves of the week, side by side.
class _SplitColumn extends StatelessWidget {
  const _SplitColumn({
    required this.title,
    required this.trips,
    required this.km,
  });
  final String title;
  final int trips;
  final double km;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          Fmt.km(km),
          style: theme.textTheme.titleLarge?.copyWith(color: AppColors.forest),
        ),
        Text(
          '$trips ${trips == 1 ? 'trip' : 'trips'}',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

String _weekSplitText(TravelAnalytics a) {
  if (a.weekdayTrips == 0) return 'Your travel is all on weekends.';
  if (a.weekendTrips == 0) return 'All your travel is on weekdays.';
  final weekdayAvg = a.weekdayKm / a.weekdayTrips;
  final weekendAvg = a.weekendKm / a.weekendTrips;
  if (weekdayAvg >= weekendAvg * 1.3) {
    return 'Weekday trips are longer than weekend ones.';
  }
  if (weekendAvg >= weekdayAvg * 1.3) {
    return 'Weekend trips are longer than weekday ones.';
  }
  return 'Weekday and weekend trips are about the same length.';
}

/// A small bar for each hour of the day, with the peak hour highlighted.
class _HourBars extends StatelessWidget {
  const _HourBars({required this.counts, required this.peakHour});

  final List<int> counts;
  final int peakHour;

  @override
  Widget build(BuildContext context) {
    final maxCount = counts.fold<int>(0, (a, c) => c > a ? c : a);
    return Column(
      children: [
        Semantics(
          label:
              'Trips by hour of day. Busiest between '
              '${TravelAnalytics.hourLabel(peakHour)} and ${TravelAnalytics.hourLabel(peakHour + 1)}.',
          child: SizedBox(
            height: 64,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var h = 0; h < 24; h++) ...[
                  if (h > 0) const SizedBox(width: 2),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeOutCubic,
                      height: maxCount == 0 ? 2 : 4 + 60 * counts[h] / maxCount,
                      decoration: BoxDecoration(
                        color: h == peakHour
                            ? AppColors.gold
                            : AppColors.forest.withValues(alpha: 0.28),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final label in const ['12am', '6am', '12pm', '6pm', '11pm'])
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 10),
                  textAlign: label == '12am'
                      ? TextAlign.left
                      : label == '11pm'
                      ? TextAlign.right
                      : TextAlign.center,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({required this.route});
  final RouteUse route;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.forestSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.route_rounded,
            size: 20,
            color: AppColors.forest,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${route.from} → ${route.to}',
                style: theme.textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '${route.trips} trips · ${Fmt.km(route.distanceKm)} · usually ${Fmt.duration(route.typical)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NoTrips extends StatelessWidget {
  const _NoTrips({required this.period});
  final InsightPeriod period;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Text(
        period == InsightPeriod.all
            ? 'No trips yet.'
            : 'No trips ${period.phrase} yet. Try "All time" to see everything.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}
