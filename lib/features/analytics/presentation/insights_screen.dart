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

/// Plain-language cards. The summary comes first, then every figure with a
/// sentence saying what it means. No charts to work out.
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

          if (!a.hasData) ...[
            const SizedBox(height: 20),
            _NoTrips(period: period),
          ] else ...[
            const SectionHeader('In short'),
            _Summary(sentences: a.sentences),
            const SectionHeader('How much you travelled'),
            _Facts([
              _Fact('Distance', Fmt.km(o.distanceKm), 'All your trips added together.'),
              _Fact('Trips', '${o.tripCount}', 'One trip is one journey, from setting off to stopping.'),
              _Fact('Time travelling', Fmt.duration(o.travelTime), 'From setting off to arriving, traffic and stops included.'),
              _Fact(
                'Average speed',
                o.avgSpeedKmh == 0 ? '–' : Fmt.kmh(o.avgSpeedKmh),
                'Only while you were moving. Time spent stopped is left out.',
              ),
              if (o.favouriteMode case final usual?)
                _Fact(
                  'How you usually travel',
                  usual.mode.label,
                  '${usual.trips} of your ${o.tripCount} trips.',
                ),
            ]),
          ],

          const SectionHeader('Money'),
          const FuelCostCard(),

          if (a.hasData) ...[
            const SectionHeader('Your habits'),
            _Facts([
              _Fact(
                'Place you go to most',
                b.mostVisited?.name ?? 'Not yet',
                b.mostVisited == null
                    ? 'Shown once you have been somewhere twice. Home is not counted.'
                    : 'You arrived there ${b.mostVisited!.visits} times. Home is not counted.',
              ),
              _Fact(
                'Usual commute',
                b.avgCommuteMinutes == null ? 'Still learning' : '${b.avgCommuteMinutes!.round()} min',
                b.avgCommuteMinutes == null
                    ? 'Shown once FlowAtlas sees you repeat the same trip on different days.'
                    : 'How long the trip you repeat most days takes, on average.',
              ),
              _Fact(
                'Busiest day',
                b.mostActiveWeekday == null ? 'No clear day' : TravelAnalytics.weekdayName(b.mostActiveWeekday!),
                b.mostActiveWeekday == null
                    ? 'Your trips are spread out, or there are too few to say.'
                    : 'The day of the week you travel most often.',
              ),
              _Fact(
                'Busiest time',
                a.peakHour == null
                    ? 'No clear time'
                    : '${TravelAnalytics.hourLabel(a.peakHour!)} to ${TravelAnalytics.hourLabel(a.peakHour! + 1)}',
                a.peakHour == null
                    ? 'There are too few trips to say yet.'
                    : 'When you set off most often. Leaving a little earlier may help you avoid traffic.',
              ),
              if (o.tripCount > 1) ...[
                _Fact('Longest trip', Fmt.km(b.longestTrip!.distanceKm), 'The furthest you went in one trip.'),
                _Fact('Shortest trip', Fmt.km(b.shortestTrip!.distanceKm), 'Short trips are often quicker on foot or by cycle.'),
              ],
            ]),
            if (a.weekdayTrips > 0 && a.weekendTrips > 0) ...[
              const SectionHeader('Weekdays and weekends'),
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
              const SectionHeader('Trips you make often'),
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '"Usually" is the time the trip takes on a typical day.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < a.routes.length; i++) ...[
                      if (i > 0) const Divider(height: 22),
                      _RouteRow(route: a.routes[i]),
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

/// The few things most worth knowing, as sentences.
class _Summary extends StatelessWidget {
  const _Summary({required this.sentences});
  final List<String> sentences;

  @override
  Widget build(BuildContext context) => SoftCard(
        color: AppColors.goldSoft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < sentences.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              Text(sentences[i], style: Theme.of(context).textTheme.bodyLarge),
            ],
          ],
        ),
      );
}

/// One figure and what it means, in words anyone can follow.
@immutable
class _Fact {
  const _Fact(this.label, this.value, this.meaning);
  final String label;
  final String value;
  final String meaning;
}

class _Facts extends StatelessWidget {
  const _Facts(this.facts);
  final List<_Fact> facts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Side by side needs room; large fonts put the figure underneath.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 14;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < facts.length; i++) ...[
            if (i > 0) const Divider(height: 26),
            () {
              final f = facts[i];
              final value = Text(
                f.value,
                style: theme.textTheme.titleMedium?.copyWith(color: AppColors.forest),
                textAlign: stacked ? TextAlign.start : TextAlign.end,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (stacked) ...[
                    Text(f.label, style: theme.textTheme.bodyLarge),
                    value,
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: Text(f.label, style: theme.textTheme.bodyLarge)),
                        const SizedBox(width: 12),
                        Expanded(flex: 2, child: value),
                      ],
                    ),
                  const SizedBox(height: 2),
                  Text(f.meaning, style: theme.textTheme.bodySmall),
                ],
              );
            }(),
          ],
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
