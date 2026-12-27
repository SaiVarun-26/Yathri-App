import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../domain/area_traffic.dart';
import '../domain/region.dart';
import '../domain/region_config.dart';
import '../domain/report_tables.dart';
import '../providers/admin_providers.dart';
import '../services/report_export.dart';
import 'portal_theme.dart';
import 'widgets/latest_trip_panel.dart';
import 'widgets/portal_widgets.dart';

/// Today at a glance. Always live and never filtered, so it means the same
/// thing whoever is looking at it.
class PortalHomePage extends ConsumerWidget {
  const PortalHomePage({super.key, required this.onOpenArea});

  /// Opens an area on the map. Null for an officer without the map.
  final ValueChanged<Area>? onOpenArea;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final overview = ref.watch(dailyOverviewProvider).value;
    if (overview == null) return const Center(child: CircularProgressIndicator());
    final now = ref.watch(portalHourProvider);
    final today = overview.today;
    final sofar = overview.finished;
    final before = overview.yesterday;
    final worst = overview.mostCongested;
    final region = ref.watch(regionProvider).config;
    final level = region.smallest;
    final tripsToday = ref.watch(areaTodayProvider(region.levels.length - 1));
    final latest = ref.watch(recentSnapshotProvider).value?.latest;

    return PortalPage(name: 'home', children: [
      Text(DateFormat('EEEE d MMMM').format(now), style: theme.textTheme.headlineMedium),
      const SizedBox(height: 2),
      Text(
        now.hour == 0
            ? 'All trips so far today.'
            : 'All trips so far today. Comparisons cover the hours up to ${hourLabel(now.hour)}.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 14),
      PortalPanel(
        child: PortalFigures(minWidth: 190, children: [
          PortalFigure(
            value: today.hasData ? formatCount(context, today.trips) : 'Under 5',
            label: 'Total trips today',
            note: _change(sofar.trips.toDouble(), before.trips.toDouble()),
          ),
          PortalFigure(
            value: '${tripsToday.values.where((n) => n > 0).length} of ${tripsToday.length}',
            label: '${level.title} coverage',
            note: '${level.titleMany} with 5 or more trips today',
          ),
          PortalFigure(
            value: today.delay == null ? '–' : '${(today.delay! * 100).round()}',
            label: 'Congestion index',
            colour: today.delay == null ? null : PortalColors.congestion(CongestionLevel.of(today.delay!)),
            note: today.delay == null
                ? 'Too few road trips'
                : 'Road trips take ${(today.delay! * 100).round()}% longer than on a clear road',
          ),
          PortalFigure(
            value: today.speedKmh == null ? '–' : region.speed(today.speedKmh!),
            label: 'Average travel speed',
            note: _change(sofar.speedKmh, before.speedKmh) ?? 'On the road, door to door',
          ),
          PortalFigure(
            value: minutesText(today.avgMinutes),
            label: 'Average trip duration',
            note: _change(sofar.avgMinutes, before.avgMinutes),
          ),
          PortalFigure(
            value: overview.peakHour == null ? '–' : '${hourLabel(overview.peakHour!)} to ${hourLabel(overview.peakHour! + 1)}',
            label: 'Peak travel hour',
            note: overview.peakHour == null ? null : '${formatCount(context, overview.hourlyToday[overview.peakHour!])} trips started',
          ),
          PortalFigure(
            value: worst?.area.name ?? '–',
            label: 'Most congested ${level.one}',
            colour: PortalColors.congestion(worst?.level),
            note: worst == null ? 'Too few road trips' : '${percentText(worst.delay, plus: true)} travel time',
          ),
          PortalFigure(
            value: co2Text(today.co2Kg),
            label: 'CO₂ estimate',
            note: _change(sofar.co2Kg, before.co2Kg) ?? 'From average emissions by distance',
          ),
          PortalFigure(
            value: today.hasData ? region.distance(today.km) : '–',
            label: 'Distance today',
            note: _change(sofar.km, before.km),
          ),
          PortalFigure(
            value: today.avgKm == null ? '–' : region.distance(today.avgKm!, exact: true),
            label: 'Average trip distance',
            note: _change(sofar.avgKm, before.avgKm),
          ),
          PortalFigure(
            value: today.mainMode?.$1.label ?? '–',
            label: 'Most used transport',
            note: today.mainMode == null ? null : '${percentText(today.mainMode!.$2)} of trips today',
          ),
          PortalFigure(
            value: overview.week == 0 ? 'Under 5' : formatCount(context, overview.week),
            label: 'Trips in the last 7 days',
            note: _change(overview.finishedWeek.toDouble(), overview.weekBefore.toDouble(), than: 'the 7 days before'),
          ),
        ]),
      ),
      if (latest != null) ...[
        const PortalHeading(
          'Latest incoming trip',
          note: 'Checks that the citizen app is sending. A group of trips shows in the figures, charts and '
              'map once it has 5.',
        ),
        LatestTripPanel(latest: latest),
      ],
      const PortalHeading('Today and yesterday', note: 'Trips by the hour they started. The pale bars are yesterday.'),
      PortalPanel(
        child: HourChart(
          hourly: overview.hourlyToday,
          before: overview.hourlyYesterday,
          peaks: [?overview.peakHour],
          height: 150,
        ),
      ),
      const PortalHeading('Last 7 days', note: 'Total trips each day. Today is still counting.'),
      PortalPanel(
        child: PortalBars(
          showValues: true,
          height: 100,
          bars: [
            for (final (day, trips) in overview.lastDays)
              PortalBar(
                DateFormat('EEE').format(day),
                trips,
                '${DateFormat('EEE d MMM').format(day)}: ${trips == 0 ? 'fewer than 5' : formatCount(context, trips)} trips',
              ),
          ],
        ),
      ),
      PortalHeading(
        'Busiest ${level.many} today',
        note: onOpenArea == null ? null : 'Select one to see its heatmap.',
      ),
      PortalPanel(
        padding: EdgeInsets.zero,
        child: _Busiest(today: tripsToday, level: level, onOpen: onOpenArea),
      ),
    ]);
  }

  /// "12% more than yesterday". Null when either side has too few trips.
  static String? _change(double? now, double? before, {String than = 'yesterday'}) {
    if (now == null || before == null || now <= 0 || before <= 0) return null;
    final pct = ((now - before) / before * 100).round();
    if (pct.abs() < 2) return 'Same as $than';
    return '${pct.abs()}% ${pct > 0 ? 'more' : 'less'} than $than';
  }
}

class _Busiest extends StatelessWidget {
  const _Busiest({required this.today, required this.level, required this.onOpen});
  final Map<Area, int> today;
  final AreaLevel level;
  final ValueChanged<Area>? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = [
      for (final e in today.entries)
        if (e.value > 0) e,
    ]..sort((a, b) => b.value.compareTo(a.value));
    if (top.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text('No ${level.one} has 5 or more trips yet today.', style: theme.textTheme.bodyMedium),
      );
    }
    return Column(children: [
      for (final e in top.take(6))
        InkWell(
          onTap: onOpen == null ? null : () => onOpen!(e.key),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PortalColors.line))),
            child: Row(children: [
              Expanded(child: Text(e.key.name, style: theme.textTheme.titleMedium)),
              const SizedBox(width: 12),
              Text('${formatCount(context, e.value)} trips', style: theme.textTheme.labelLarge),
              if (onOpen != null) ...const [
                SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 18, color: PortalColors.inkMuted),
              ],
            ]),
          ),
        ),
    ]);
  }
}
