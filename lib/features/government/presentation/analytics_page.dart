import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../trips/presentation/mode_visuals.dart';
import '../domain/area_traffic.dart';
import '../domain/mobility_analytics.dart';
import '../domain/region_config.dart';
import '../domain/report_tables.dart';
import '../domain/travel_totals.dart';
import '../providers/admin_providers.dart';
import '../services/report_export.dart';
import 'portal_theme.dart';
import 'widgets/portal_charts.dart';
import 'widgets/portal_table.dart';
import 'widgets/portal_widgets.dart';

/// Every figure for the chosen dates and times, ready to export.
class AnalyticsPage extends ConsumerWidget {
  const AnalyticsPage({super.key, required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(filteredTripsProvider).value ?? const [];
    final totals = TravelTotals.of(trips, ref.watch(congestionModelProvider));
    final hours = ref.watch(dayHoursProvider(null));
    final region = ref.watch(regionProvider).config;
    final modes = summary.modeShare.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return PortalPage(name: 'analytics', children: [
      _ExportBar(summary: summary, totals: totals),
      PortalPanel(
        child: PortalFigures(children: [
          PortalFigure(label: 'Trips', value: totals.trips, format: (n) => region.count(n.round())),
          PortalFigure(
            label: 'Distance travelled',
            value: totals.km,
            format: (n) => region.distance(n.toDouble()),
            note: totals.avgKm == null ? null : '${region.distance(totals.avgKm!, exact: true)} a trip',
          ),
          PortalFigure.text(label: 'Average duration', text: minutesText(totals.avgMinutes)),
          PortalFigure(label: 'Average road speed', value: totals.speedKmh, format: (n) => region.speed(n.toDouble())),
          PortalFigure(
            label: 'Extra travel time',
            value: totals.delay,
            format: (n) => percentText(n.toDouble(), plus: true),
            level: totals.delay == null ? null : CongestionLevel.of(totals.delay!),
          ),
          PortalFigure.text(
            label: 'Peak hours',
            text: summary.peakHours.isEmpty ? '–' : summary.peakHours.map(hourLabel).join(', '),
          ),
          PortalFigure(label: 'Public transport', value: totals.publicShare, format: (n) => percentText(n.toDouble())),
          PortalFigure.text(label: 'CO₂ estimate', text: co2Text(totals.co2Kg)),
        ]),
      ),
      PortalRow(children: [
        (
          2,
          PortalPanel(
            title: 'Trips by hour',
            note: 'By the hour they started, ${region.clock.name}.',
            child: HourChart(hourly: hours.hourly, peaks: hours.marked, height: 232),
          ),
        ),
        (
          1,
          PortalPanel(
            title: 'Mode split',
            child: Column(children: [
              for (final e in modes)
                BarRow(
                  icon: e.key.icon,
                  label: e.key.label,
                  share: e.value / modes.first.value,
                  value: percentText(e.value),
                ),
            ]),
          ),
        ),
      ]),
      PortalRow(children: [
        (
          2,
          PortalPanel(
            title: 'Trips per day',
            note: 'A column a week. Darker days are busier.',
            child: HeatCalendar(days: summary.dailyTrips),
          ),
        ),
        (1, const _WeekSplit()),
      ]),
      const _HoursByArea(),
      const _MonthlyTrend(),
      PortalPanel(
        title: '${region.smallest.title} comparison',
        note: 'Select a column to sort by it.',
        padding: const EdgeInsets.only(top: Gap.x2, bottom: Gap.x1),
        child: const _AreaTable(),
      ),
    ]);
  }
}

class _ExportBar extends ConsumerWidget {
  const _ExportBar({required this.summary, required this.totals});
  final MobilitySummary summary;
  final TravelTotals totals;

  Future<void> _run(BuildContext context, Future<void> Function() export) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await export();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not create the file. Please try again.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(portalHourProvider);
    final region = ref.watch(regionProvider);
    final areas = ref.watch(smallestAreasProvider);
    final sample = ref.watch(adminDemoModeProvider);
    final filter = describeFilter(ref.watch(trafficFilterProvider), now);
    final filterTitle = '${filter[0].toUpperCase()}${filter.substring(1)}';
    // An export waits for the monthly trend instead of leaving it out.
    Future<List<(DateTime, TravelTotals)>> months() async {
      if (!sample) await ref.read(earlierTripsProvider.future);
      return ref.read(monthlyTrendProvider).requireValue.months;
    }

    final tables = <String, FutureOr<ReportTable> Function()>{
      region.config.smallest.titleMany: () => ReportTables.areas(areas, region.config),
      'Hours of the day': () => ReportTables.hours(summary),
      'Days': () => ReportTables.days(summary),
      'Months': () async => ReportTables.months(await months(), region.config),
      'Mode split': () => ReportTables.modes(summary),
      'Origin and destination': () => ReportTables.flows(summary, region),
    };

    return Wrap(
      spacing: Gap.x1,
      runSpacing: Gap.x1,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(filterTitle, style: Theme.of(context).textTheme.titleMedium),
        Wrap(spacing: Gap.x1, runSpacing: Gap.x1, children: [
          MenuAnchor(
            menuChildren: [
              for (final MapEntry(key: label, value: build) in tables.entries)
                MenuItemButton(
                  onPressed: () => _run(context, () async => ReportExport.csv(await build(), now, sample: sample)),
                  child: Text(label),
                ),
            ],
            builder: (_, menu, _) => OutlinedButton.icon(
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
              icon: const Icon(Icons.table_view_outlined),
              label: const Text('Export CSV'),
            ),
          ),
          OutlinedButton.icon(
            onPressed: () => _run(
              context,
              () async => ReportExport.pdf(ReportData(
                region: region.config,
                filter: filterTitle,
                createdAt: region.config.clock.now(),
                totals: totals,
                summary: summary,
                weekday: ref.read(weekSplitProvider).$1,
                weekend: ref.read(weekSplitProvider).$2,
                areas: areas,
                sample: sample,
                months: await months(),
              )),
            ),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Export PDF'),
          ),
        ]),
      ],
    );
  }
}

const _measures = ['Trips', 'Average distance', 'Average time', 'Road speed', 'Extra time', 'Public transport', 'CO₂'];

List<String> _cells(RegionConfig region, TravelTotals t) => [
      t.hasData ? region.count(t.trips) : 'Under 5',
      t.avgKm == null ? '–' : region.distance(t.avgKm!, exact: true),
      minutesText(t.avgMinutes),
      t.speedKmh == null ? '–' : region.speed(t.speedKmh!),
      percentText(t.delay, plus: true),
      percentText(t.publicShare),
      co2Text(t.co2Kg),
    ];

/// What each of [_measures] sorts by. Places without enough trips stay last.
List<num?> _values(TravelTotals t) => [
      t.hasData ? t.trips : null,
      t.avgKm,
      t.avgMinutes,
      t.speedKmh,
      t.delay,
      t.publicShare,
      t.hasData ? t.co2Kg : null,
    ];

/// Weekdays beside weekends, a measure a line.
class _WeekSplit extends ConsumerWidget {
  const _WeekSplit();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final region = ref.watch(regionProvider).config;
    final (weekday, weekend) = ref.watch(weekSplitProvider);
    final (a, b) = (_cells(region, weekday), _cells(region, weekend));
    return PortalPanel(
      title: 'Weekdays and weekends',
      note: 'For the chosen dates and times.',
      padding: const EdgeInsets.only(top: Gap.x1),
      child: PortalTable(
        name: 'week',
        columns: const [
          PortalColumn('', numeric: false, width: 104),
          PortalColumn('Mon to Fri', width: 72),
          PortalColumn('Sat and Sun', width: 72),
        ],
        rows: [for (var i = 0; i < _measures.length; i++) PortalTableRow(cells: [_measures[i], a[i], b[i]])],
      ),
    );
  }
}

/// The busiest areas' days next to each other.
class _HoursByArea extends ConsumerWidget {
  const _HoursByArea();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final region = ref.watch(regionProvider).config;
    final hours = ref.watch(areaHoursProvider);
    final top = ref.watch(smallestAreasProvider).where((a) => a.hasData).take(8).toList();
    if (top.isEmpty) return const SizedBox.shrink();
    return PortalPanel(
      title: 'Busiest ${region.smallest.many} through the day',
      note: 'Trips by hour on the chosen dates. Each line has its own scale, to compare the shape of the day.',
      child: LayoutBuilder(builder: (context, box) {
        final fit = (box.maxWidth / MediaQuery.textScalerOf(context).scale(200)).floor();
        final columns = fit >= 8 ? 8 : fit >= 4 ? 4 : fit.clamp(1, 2);
        final width = (box.maxWidth - Gap.x3 * (columns - 1)) / columns;
        return Wrap(spacing: Gap.x3, runSpacing: Gap.x3, children: [
          for (final a in top)
            SizedBox(
              width: width,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(a.area.name, style: theme.textTheme.titleSmall)),
                  Text(region.count(a.trips), style: theme.textTheme.bodySmall),
                ]),
                const SizedBox(height: Gap.x1),
                CurveChart(
                  values: hours[a.area]!,
                  labels: const [],
                  axis: false,
                  height: 48,
                  describe: (h) => (
                    '${hourLabel(h)} to ${hourLabel(h + 1)}',
                    hours[a.area]![h] == 0 ? 'under 5 trips' : '${region.count(hours[a.area]![h])} trips',
                  ),
                  meaning: 'Trips by hour in ${a.area.name}. Busiest at ${peakLabel(a.peakHour)}.',
                ),
              ]),
            ),
        ]);
      }),
    );
  }

  static String peakLabel(int? hour) => hour == null ? 'no clear hour' : hourLabel(hour);
}

class _MonthlyTrend extends ConsumerWidget {
  const _MonthlyTrend();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final region = ref.watch(regionProvider).config;
    final month = DateFormat('MMM y');
    Widget panel(Widget child) =>
        PortalPanel(title: 'Monthly trend', note: 'The last 12 months, whatever the filters.', child: child);

    return switch (ref.watch(monthlyTrendProvider)) {
      AsyncData(:final value) when value.months.isEmpty =>
        panel(Text('No month has 5 or more trips yet.', style: theme.textTheme.bodyMedium)),
      AsyncData(:final value) => PortalRow(from: 1640, children: [
          (
            2,
            panel(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              CurveChart(
                values: [for (final (_, t) in value.months) t.trips],
                labels: [for (final (m, _) in value.months) DateFormat('MMM').format(m)],
                height: 232,
                describe: (i) => (month.format(value.months[i].$1), '${region.count(value.months[i].$2.trips)} trips'),
                meaning: 'Trips by month, from ${month.format(value.months.first.$1)} '
                    'to ${month.format(value.months.last.$1)}.',
              ),
              if (value.truncated)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.x1),
                  child: Text(
                    'There are more trips than can be loaded at once, so the earliest months are incomplete.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ])),
          ),
          (
            3,
            PortalPanel(
              title: 'By month',
              padding: const EdgeInsets.only(top: Gap.x1),
              child: PortalTable(
                name: 'months',
                sortBy: 0,
                columns: [
                  const PortalColumn('Month', numeric: false, width: 72),
                  for (final m in _measures) PortalColumn(m),
                ],
                rows: [
                  for (final (m, t) in value.months.reversed)
                    PortalTableRow(
                      cells: [month.format(m), ..._cells(region, t)],
                      values: [m.millisecondsSinceEpoch, ..._values(t)],
                    ),
                ],
              ),
            ),
          ),
        ]),
      AsyncError() => panel(Row(children: [
          const Expanded(child: Text('Could not load the last 12 months.')),
          TextButton(onPressed: () => ref.invalidate(earlierTripsProvider), child: const Text('Try again')),
        ])),
      _ => panel(const Align(alignment: Alignment.centerLeft, child: PortalLoader())),
    };
  }
}

class _AreaTable extends ConsumerWidget {
  const _AreaTable();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final region = ref.watch(regionProvider).config;
    return PortalTable(
      name: 'areas',
      sortBy: 1,
      search: 'Find a ${region.smallest.one}',
      columns: [
        PortalColumn(region.smallest.title, numeric: false, width: 152),
        for (final m in _measures) PortalColumn(m),
      ],
      rows: [
        for (final a in ref.watch(smallestAreasProvider))
          PortalTableRow(
            lead: StatusDot(PortalColors.congestion(a.level)),
            cells: [a.area.name, ..._cells(region, a.totals)],
            values: [a.area.name, ..._values(a.totals)],
          ),
      ],
    );
  }
}
