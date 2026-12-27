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
import 'widgets/portal_widgets.dart';

/// Every figure for the chosen dates and times, ready to export.
class AnalyticsPage extends ConsumerWidget {
  const AnalyticsPage({super.key, required this.summary});
  final MobilitySummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(filteredTripsProvider).value ?? const [];
    final totals = TravelTotals.of(trips, ref.watch(congestionModelProvider));
    final (weekday, weekend) = ref.watch(weekSplitProvider);
    final hours = ref.watch(dayHoursProvider(null));
    final month = DateFormat('MMM y');
    final date = DateFormat('d MMM');
    final region = ref.watch(regionProvider).config;

    return PortalPage(name: 'analytics', children: [
      _ExportBar(summary: summary, totals: totals),
      const SizedBox(height: 12),
      PortalPanel(
        child: PortalFigures(minWidth: 150, children: [
          PortalFigure(value: formatCount(context, totals.trips), label: 'Trips'),
          PortalFigure(
            value: region.distance(totals.km),
            label: 'Distance travelled',
            note: totals.avgKm == null ? null : '${region.distance(totals.avgKm!, exact: true)} a trip',
          ),
          PortalFigure(value: minutesText(totals.avgMinutes), label: 'Average duration'),
          PortalFigure(
            value: totals.speedKmh == null ? '–' : region.speed(totals.speedKmh!),
            label: 'Average road speed',
          ),
          PortalFigure(
            value: percentText(totals.delay, plus: true),
            label: 'Extra travel time',
            colour: totals.delay == null ? null : PortalColors.congestion(CongestionLevel.of(totals.delay!)),
          ),
          PortalFigure(
            value: summary.peakHours.isEmpty ? '–' : summary.peakHours.map(hourLabel).join(', '),
            label: 'Peak hours',
          ),
          PortalFigure(value: percentText(totals.publicShare), label: 'Public transport'),
          PortalFigure(value: co2Text(totals.co2Kg), label: 'CO₂ estimate'),
        ]),
      ),
      PortalHeading('Peak hours', note: 'Trips by the hour they started, ${region.clock.name}.'),
      PortalPanel(child: HourChart(hourly: hours.hourly, peaks: hours.marked, height: 160)),
      const PortalHeading('Mode split'),
      PortalPanel(
        child: Column(children: [
          for (final e in (summary.modeShare.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
            ShareRow(icon: e.key.icon, label: e.key.label, share: e.value),
        ]),
      ),
      const PortalHeading('Weekdays and weekends', note: 'For the chosen dates and times.'),
      _TotalsTable(name: 'week', first: '', rows: [('Monday to Friday', weekday), ('Saturday and Sunday', weekend)]),
      const PortalHeading('Trips per day'),
      PortalPanel(
        child: summary.dailyTrips.isEmpty
            ? Text('No day has 5 or more trips.', style: Theme.of(context).textTheme.bodyMedium)
            : PortalBars(bars: [
                for (final e in summary.dailyTrips)
                  PortalBar(date.format(e.key), e.value, '${date.format(e.key)}: ${formatCount(context, e.value)} trips'),
              ]),
      ),
      const PortalHeading('Monthly trend', note: 'The last 12 months, whatever the filters.'),
      switch (ref.watch(monthlyTrendProvider)) {
        AsyncData(:final value) when value.months.isEmpty => PortalPanel(
            child: Text('No month has 5 or more trips yet.', style: Theme.of(context).textTheme.bodyMedium),
          ),
        AsyncData(:final value) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PortalPanel(
              child: PortalBars(showValues: true, bars: [
                for (final (m, t) in value.months)
                  PortalBar(DateFormat('MMM').format(m), t.trips, '${month.format(m)}: ${formatCount(context, t.trips)} trips'),
              ]),
            ),
            const SizedBox(height: 8),
            _TotalsTable(name: 'months', first: 'Month', rows: [
              for (final (m, t) in value.months.reversed) (month.format(m), t),
            ]),
            if (value.truncated)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'There are more trips than can be loaded at once, so the earliest months are incomplete.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ]),
        AsyncError() => PortalPanel(
            child: Row(children: [
              const Expanded(child: Text('Could not load the last 12 months.')),
              TextButton(onPressed: () => ref.invalidate(earlierTripsProvider), child: const Text('Try again')),
            ]),
          ),
        _ => const PortalPanel(child: LinearProgressIndicator()),
      },
      PortalHeading('${region.smallest.title} comparison', note: 'Select a column to sort by it.'),
      const _AreaTable(),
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
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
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
            icon: const Icon(Icons.table_view_outlined, size: 18),
            label: const Text('Export CSV'),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => _run(
            context,
            () async => ReportExport.pdf(ReportData(
              region: region.config,
              filter: '${filter[0].toUpperCase()}${filter.substring(1)}',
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
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
          label: const Text('Export PDF'),
        ),
        Text(filter, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// One row of totals per group, scrolling sideways when it does not fit.
class _TotalsTable extends ConsumerWidget {
  const _TotalsTable({required this.name, required this.first, required this.rows});
  final String name;
  final String first;
  final List<(String, TravelTotals)> rows;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _WideTable(
        name: name,
        table: DataTable(
          columnSpacing: 24,
          dataRowMinHeight: 40,
          dataRowMaxHeight: double.infinity,
          headingTextStyle: _heading(context),
          dataTextStyle: Theme.of(context).textTheme.bodyMedium,
          columns: [
            DataColumn(label: Text(first)),
            for (final c in _columns) DataColumn(label: Text(c), numeric: true),
          ],
          rows: [
            for (final (label, totals) in rows)
              DataRow(cells: [DataCell(Text(label)), for (final v in _cells(ref.watch(regionProvider).config, totals)) DataCell(Text(v))]),
          ],
        ),
      );
}

const _columns = ['Trips', 'Average distance', 'Average time', 'Road speed', 'Extra time', 'Public transport', 'CO₂'];

List<String> _cells(RegionConfig region, TravelTotals t) => [
      t.hasData ? region.count(t.trips) : 'Under 5',
      t.avgKm == null ? '–' : region.distance(t.avgKm!, exact: true),
      minutesText(t.avgMinutes),
      t.speedKmh == null ? '–' : region.speed(t.speedKmh!),
      percentText(t.delay, plus: true),
      percentText(t.publicShare),
      co2Text(t.co2Kg),
    ];

TextStyle? _heading(BuildContext context) =>
    Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600);

class _WideTable extends StatelessWidget {
  const _WideTable({required this.name, required this.table});
  final String name;
  final Widget table;

  @override
  Widget build(BuildContext context) => PortalPanel(
        padding: EdgeInsets.zero,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            key: PageStorageKey('table-$name'),
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(constraints: BoxConstraints(minWidth: box.maxWidth), child: table),
          ),
        ),
      );
}

class _AreaTable extends ConsumerStatefulWidget {
  const _AreaTable();

  @override
  ConsumerState<_AreaTable> createState() => _AreaTableState();
}

class _AreaTableState extends ConsumerState<_AreaTable> {
  int _column = 1;
  bool _ascending = false;

  /// What each column sorts by. Areas without enough trips stay last.
  static num? _value(AreaTraffic d, int column) {
    final t = d.totals;
    return switch (column) {
      1 => t.hasData ? t.trips : null,
      2 => t.avgKm,
      3 => t.avgMinutes,
      4 => t.speedKmh,
      5 => t.delay,
      6 => t.publicShare,
      _ => t.hasData ? t.co2Kg : null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final areas = [...ref.watch(smallestAreasProvider)]..sort((a, b) {
        if (_column == 0) return (_ascending ? 1 : -1) * a.area.name.compareTo(b.area.name);
        final (x, y) = (_value(a, _column), _value(b, _column));
        if (x == null || y == null) return x == y ? 0 : (x == null ? 1 : -1);
        return (_ascending ? 1 : -1) * x.compareTo(y);
      });
    void sort(int column, bool ascending) => setState(() {
          _column = column;
          _ascending = ascending;
        });

    return _WideTable(
      name: 'areas',
      table: DataTable(
        sortColumnIndex: _column,
        sortAscending: _ascending,
        columnSpacing: 24,
        dataRowMinHeight: 40,
        dataRowMaxHeight: double.infinity,
        headingTextStyle: _heading(context),
        dataTextStyle: Theme.of(context).textTheme.bodyMedium,
        columns: [
          DataColumn(label: Text(ref.watch(regionProvider).config.smallest.title), onSort: sort),
          for (final c in _columns) DataColumn(label: Text(c), numeric: true, onSort: sort),
        ],
        rows: [
          for (final a in areas)
            DataRow(cells: [
              DataCell(Text(a.area.name)),
              for (final v in _cells(ref.watch(regionProvider).config, a.totals)) DataCell(Text(v)),
            ]),
        ],
      ),
    );
  }
}
