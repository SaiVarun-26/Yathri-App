import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../domain/area_traffic.dart';
import '../domain/daily_overview.dart';
import '../domain/region.dart';
import '../domain/report_tables.dart';
import '../providers/admin_providers.dart';
import '../services/report_export.dart';
import 'portal_theme.dart';
import 'widgets/latest_trip_panel.dart';
import 'widgets/portal_charts.dart';
import 'widgets/portal_widgets.dart';
import 'widgets/region_map.dart';
import 'widgets/traffic_panel.dart';

/// Today at a glance: the region with today's trips on it, and an executive
/// summary beside it. Always live and never filtered, so it means the same
/// thing whoever is looking at it.
class PortalHomePage extends ConsumerWidget {
  const PortalHomePage({super.key, required this.onOpenArea});

  /// Opens an area on the map. Null for an officer without the map, who gets
  /// the summary as a page of its own.
  final ValueChanged<Area>? onOpenArea;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(dailyOverviewProvider).value;
    if (overview == null) return const Center(child: PortalLoader());
    final open = onOpenArea;
    final region = ref.watch(regionProvider);
    final smallest = region.config.levels.length - 1;
    final latest = ref.watch(recentSnapshotProvider).value?.latest;

    if (open == null) {
      return PortalPage(name: 'home', children: [
        PortalRow(children: [
          (1, PortalPanel(child: _Headline(overview: overview))),
          (1, PortalPanel(title: 'Today in figures', note: _figuresNote, child: _Figures(overview: overview))),
        ]),
        PortalRow(children: [
          (1, PortalPanel(title: 'Last 7 days', child: _Week(overview: overview))),
          (1, PortalPanel(title: 'Busiest ${region.config.smallest.many} today', child: const _Busiest(onOpen: null))),
        ]),
        if (latest != null)
          PortalPanel(title: 'Latest incoming trip', note: _latestNote, child: LatestTripPanel(latest: latest)),
      ]);
    }

    final areas = ref.watch(areaTodayTrafficProvider(smallest));
    final cells = ref.watch(heatTodayProvider);
    return MapWithPanel(
      map: (beside) => RegionMap(
        content: MapContent(
          open: null,
          level: region.config.smallest,
          areas: areas,
          cells: cells,
          mostTrips: areas.isEmpty ? 0 : areas.first.trips,
          cellKm: wideBlock,
          mostInCell: cells.isEmpty ? 0 : cells.first.weight,
          loading: false,
        ),
        onOpen: (area) => area == null ? null : open(area),
        besidePanel: beside,
      ),
      panel: ListView(
        key: const PageStorageKey('portal-home'),
        padding: const EdgeInsets.symmetric(vertical: Gap.x2),
        children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: Gap.x2), child: _Headline(overview: overview)),
          PanelSection(
            title: 'Today in figures',
            note: _figuresNote,
            child: _Figures(overview: overview),
          ),
          if (latest != null)
            PanelSection(title: 'Latest incoming trip', note: _latestNote, child: LatestTripPanel(latest: latest)),
          PanelSection(title: 'Last 7 days', child: _Week(overview: overview)),
          PanelSection(
            title: 'Busiest ${region.config.smallest.many} today',
            note: 'Select one to see its heatmap.',
            flush: true,
            child: _Busiest(onOpen: open),
          ),
        ],
      ),
    );
  }

  static const _figuresNote = 'Against the same hours of yesterday.';
  static const _latestNote = 'Checks that the citizen app is sending. A group of trips shows in the figures, charts and '
      'map once it has 5.';
}

/// The one figure to take away, and its shape over the day.
class _Headline extends ConsumerWidget {
  const _Headline({required this.overview});
  final DailyOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = ref.watch(portalHourProvider);
    final today = overview.today;
    final change = changeText(overview.finished.trips.toDouble(), overview.yesterday.trips.toDouble());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(DateFormat('EEEE d MMMM').format(now), style: theme.textTheme.titleMedium),
      const SizedBox(height: Gap.x2),
      Text('TODAY', style: theme.textTheme.labelSmall),
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Count(
              today.hasData ? today.trips : null,
              (n) => formatCount(context, n.round()),
              missing: 'Under 5',
              style: theme.textTheme.displaySmall,
            ),
          ),
        ),
        const SizedBox(width: Gap.x1),
        Text('Trips', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w400)),
      ]),
      Text(
        [
          if (change != null) '$change vs yesterday',
          if (change != null && now.hour > 0) 'up to ${hourLabel(now.hour)}',
          if (change == null) 'All trips so far today',
        ].join(', '),
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: Gap.x2),
      HourChart(
        hourly: overview.hourlyToday,
        before: overview.hourlyYesterday,
        peaks: [?overview.peakHour],
        until: now.hour,
        height: 112,
      ),
      const SizedBox(height: Gap.x1),
      Row(children: [
        Container(width: 12, height: 2, color: PortalColors.accent),
        const SizedBox(width: Gap.x1),
        Text('Today', style: theme.textTheme.bodySmall),
        const SizedBox(width: Gap.x2),
        for (var i = 0; i < 2; i++)
          Padding(
            padding: EdgeInsets.only(left: i * 2),
            child: const SizedBox(width: 5, height: 1.5, child: ColoredBox(color: PortalColors.mark)),
          ),
        const SizedBox(width: Gap.x1),
        Text('Yesterday', style: theme.textTheme.bodySmall),
      ]),
    ]);
  }
}

/// Everything else about today, a line each.
class _Figures extends ConsumerWidget {
  const _Figures({required this.overview});
  final DailyOverview overview;

  /// Blank rather than absent, so the figures of every line stay in a column.
  static String _change(double? now, double? before) => changeText(now, before) ?? '';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final region = ref.watch(regionProvider).config;
    final level = region.smallest;
    final today = overview.today;
    final sofar = overview.finished;
    final before = overview.yesterday;
    final worst = overview.mostCongested;
    final peak = overview.peakHour;
    final covered = ref.watch(areaTodayProvider(region.levels.length - 1));

    return Column(children: [
      SummaryRow(
        label: 'Congestion index',
        value: Count(today.delay == null ? null : (today.delay! * 100).round(), (n) => '${n.round()}'),
        level: today.delay == null ? null : CongestionLevel.of(today.delay!),
        change: '',
        meaning: today.delay == null
            ? 'Too few road trips'
            : 'Road trips take ${(today.delay! * 100).round()}% longer than on a clear road',
      ),
      SummaryRow(
        label: 'Most congested ${level.one}',
        value: Text(worst?.area.name ?? '–'),
        change: worst == null ? '' : percentText(worst.delay, plus: true),
        level: worst?.level,
        meaning: worst == null ? 'Too few road trips' : '${percentText(worst.delay, plus: true)} travel time on the road',
      ),
      SummaryRow(
        label: 'Average travel speed',
        value: Count(today.speedKmh, (n) => region.speed(n.toDouble())),
        change: _change(sofar.speedKmh, before.speedKmh),
        meaning: 'On the road, door to door',
      ),
      SummaryRow(
        label: 'Average trip duration',
        value: Text(minutesText(today.avgMinutes)),
        change: _change(sofar.avgMinutes, before.avgMinutes),
      ),
      SummaryRow(
        label: 'Average trip distance',
        value: Count(today.avgKm, (n) => region.distance(n.toDouble(), exact: true)),
        change: _change(sofar.avgKm, before.avgKm),
      ),
      SummaryRow(
        label: 'Distance today',
        value: Count(today.hasData ? today.km : null, (n) => region.distance(n.toDouble())),
        change: _change(sofar.km, before.km),
      ),
      SummaryRow(
        label: 'Peak travel hour',
        value: Text(peak == null ? '–' : '${hourLabel(peak)} to ${hourLabel(peak + 1)}'),
        change: '',
        meaning: peak == null ? null : '${formatCount(context, overview.hourlyToday[peak])} trips started',
      ),
      SummaryRow(
        label: 'Most used transport',
        value: Text(today.mainMode?.$1.label ?? '–'),
        change: today.mainMode == null ? '' : percentText(today.mainMode!.$2),
        meaning: today.mainMode == null ? null : '${percentText(today.mainMode!.$2)} of trips today',
      ),
      SummaryRow(
        label: 'CO₂ estimate',
        value: Text(co2Text(today.co2Kg)),
        change: _change(sofar.co2Kg, before.co2Kg),
        meaning: 'From average emissions by distance',
      ),
      SummaryRow(
        label: '${level.title} coverage',
        value: Text('${covered.values.where((n) => n > 0).length} of ${covered.length}'),
        change: '',
        meaning: '${level.titleMany} with 5 or more trips today',
      ),
    ]);
  }
}

class _Week extends StatelessWidget {
  const _Week({required this.overview});
  final DailyOverview overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final change = changeText(overview.finishedWeek.toDouble(), overview.weekBefore.toDouble());
    final most = overview.lastDays.fold(1, (a, d) => math.max(a, d.$2));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Count(
          overview.week == 0 ? null : overview.week,
          (n) => formatCount(context, n.round()),
          missing: 'Under 5',
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(width: Gap.x1),
        Expanded(
          child: Text(change == null ? 'trips' : 'trips, $change vs the 7 days before', style: theme.textTheme.bodySmall),
        ),
      ]),
      const SizedBox(height: Gap.x1),
      for (final (i, (day, trips)) in overview.lastDays.indexed)
        BarRow(
          label: i == overview.lastDays.length - 1 ? 'Today, so far' : DateFormat('EEE d MMM').format(day),
          share: trips / most,
          value: trips == 0 ? 'Under 5' : formatCount(context, trips),
          strong: i == overview.lastDays.length - 1,
        ),
    ]);
  }
}

class _Busiest extends ConsumerWidget {
  const _Busiest({required this.onOpen});
  final ValueChanged<Area>? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final region = ref.watch(regionProvider).config;
    final top = ref.watch(areaTodayTrafficProvider(region.levels.length - 1)).where((a) => a.hasData).take(6).toList();
    if (top.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: onOpen == null ? 0 : Gap.x2),
        child: Text(
          'No ${region.smallest.one} has 5 or more trips yet today.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    return Column(children: [
      for (final a in top)
        BarRow(
          label: a.area.name,
          share: a.trips / top.first.trips,
          value: formatCount(context, a.trips),
          onTap: onOpen == null ? null : () => onOpen!(a.area),
        ),
    ]);
  }
}
