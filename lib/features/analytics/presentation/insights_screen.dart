import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/panel.dart';
import '../../../core/widgets/skeleton.dart';
import '../../fuel/presentation/fuel_cost_card.dart';
import '../../reports/presentation/report_screen.dart';
import '../../trips/providers/trip_providers.dart';
import '../domain/travel_analytics.dart';
import '../providers/analytics_providers.dart';

/// What the trips say, in plain language. A few sentences first, then every
/// figure with what it means.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = ref.watch(tripsProvider.select((t) => t.isLoading && !t.hasValue));
    final hasTrips = ref.watch(tripListProvider.select((t) => t.isNotEmpty));
    return SafeArea(
      child: ListView(
        key: const PageStorageKey('insights'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Gaps.page, Gaps.m, Gaps.page, Gaps.xxl),
        children: [
          const PageTitle('Insights'),
          const SizedBox(height: Gaps.m),
          if (loading)
            const TripListSkeleton()
          else if (!hasTrips)
            const EmptyState(
              icon: Icons.insights_rounded,
              title: 'These start with your first trip',
              message: 'Distance, fuel cost, habits and tips appear here as trips are recorded.',
            )
          else
            const _Insights(),
        ],
      ),
    );
  }
}

class _Insights extends ConsumerWidget {
  const _Insights();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final period = ref.watch(insightPeriodProvider);
    final a = ref.watch(travelAnalyticsProvider);
    final o = a.overview;
    final b = a.behaviour;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SegmentedButton<InsightPeriod>(
        showSelectedIcon: false,
        segments: [
          for (final p in InsightPeriod.values)
            ButtonSegment(
              value: p,
              // Shrinks rather than breaking inside the button.
              label: FittedBox(fit: BoxFit.scaleDown, child: Text(p.label, maxLines: 1)),
            ),
        ],
        selected: {period},
        onSelectionChanged: (s) => ref.read(insightPeriodProvider.notifier).select(s.first),
      ),
      if (!a.hasData)
        Padding(
          padding: const EdgeInsets.only(top: Gaps.xl),
          child: Text(
            period == InsightPeriod.all ? 'No trips yet.' : 'No trips ${period.phrase} yet. Try "All time" to see everything.',
            style: text.bodyMedium?.copyWith(color: AppColors.muted),
          ),
        )
      else ...[
        const SizedBox(height: Gaps.xl),
        for (var i = 0; i < a.sentences.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: Gaps.m),
            // The first is the headline; the rest support it.
            child: Text(
              a.sentences[i],
              style: i == 0 ? text.headlineSmall : text.bodyLarge?.copyWith(color: AppColors.muted),
            ),
          ),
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
            _Fact('How you usually travel', usual.mode.label, '${usual.trips} of your ${o.tripCount} trips.'),
        ]),
      ],
      const SectionHeader('Fuel'),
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
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FigureGrid(figures: [
                (Fmt.km(a.weekdayKm), 'Monday to Friday, ${_trips(a.weekdayTrips)}'),
                (Fmt.km(a.weekendKm), 'Weekends, ${_trips(a.weekendTrips)}'),
              ]),
              const SizedBox(height: Gaps.l),
              Text(_weekSplitText(a), style: text.bodySmall),
            ]),
          ),
        ],
        if (a.routes.isNotEmpty) ...[
          const SectionHeader('Trips you make often'),
          PanelList(children: [
            for (final r in a.routes)
              PanelRow(
                title: '${r.from} → ${r.to}',
                subtitle: '${_trips(r.trips)} of ${Fmt.km(r.distanceKm)}, usually ${Fmt.duration(r.typical)}',
              ),
          ]),
        ],
      ],
      const SizedBox(height: Gaps.xl),
      PanelList(inset: PanelRow.iconInset, children: [
        PanelRow(
          icon: Icons.auto_stories_outlined,
          title: 'Monthly and yearly report',
          subtitle: 'A summary you can share as a picture',
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReportScreen())),
        ),
      ]),
    ]);
  }
}

String _trips(int n) => '$n ${n == 1 ? 'trip' : 'trips'}';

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
    final text = Theme.of(context).textTheme;
    // Side by side needs room; large fonts put the figure underneath.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 14;
    return PanelList(children: [
      for (final f in facts)
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gaps.l, vertical: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (stacked) ...[
                Text(f.label, style: text.titleSmall),
                Text(f.value, style: text.titleMedium?.copyWith(color: AppColors.accent)),
              ] else
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 3, child: Text(f.label, style: text.titleSmall)),
                  const SizedBox(width: Gaps.m),
                  Expanded(
                    flex: 2,
                    child: Text(
                      f.value,
                      textAlign: TextAlign.end,
                      style: text.titleMedium?.copyWith(color: AppColors.accent),
                    ),
                  ),
                ]),
              const SizedBox(height: 2),
              Text(f.meaning, style: text.bodySmall),
            ]),
          ),
        ),
    ]);
  }
}

String _weekSplitText(TravelAnalytics a) {
  final weekdayAvg = a.weekdayKm / a.weekdayTrips;
  final weekendAvg = a.weekendKm / a.weekendTrips;
  if (weekdayAvg >= weekendAvg * 1.3) return 'Weekday trips are longer than weekend ones.';
  if (weekendAvg >= weekdayAvg * 1.3) return 'Weekend trips are longer than weekday ones.';
  return 'Weekday and weekend trips are about the same length.';
}
