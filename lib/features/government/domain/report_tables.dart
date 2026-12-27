import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import 'area_traffic.dart';
import 'mobility_analytics.dart';
import 'region.dart';
import 'region_config.dart';
import 'traffic_filter.dart';
import 'travel_totals.dart';

/// A plain table of figures, ready for a spreadsheet.
@immutable
class ReportTable {
  const ReportTable(this.name, this.columns, this.rows);

  /// Used in the file name.
  final String name;
  final List<String> columns;

  /// Numbers stay numbers. Null means "too few trips to show".
  final List<List<Object?>> rows;

  /// Comma-separated values. The byte order mark makes Excel read it as UTF-8.
  /// [source] fills a last column, so the first row stays the column names.
  String toCsv({required String source}) {
    String cell(Object? v) {
      final s = v == null ? '' : '$v';
      return s.contains(RegExp('[",\r\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
    }

    final lines = [
      [...columns, 'Source'],
      for (final row in rows) [...row, source],
    ];
    return '\uFEFF${lines.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }
}

/// The figures on screen as tables. Every number has already been through the
/// five-trip minimum, so an export never reveals more than the portal does.
abstract final class ReportTables {
  static num? _round(double? v, [int digits = 1]) => v == null ? null : num.parse(v.toStringAsFixed(digits));
  static num? _percent(double? v) => v == null ? null : (v * 100).round();

  static List<String> _totals(Units u) => [
        'Trips',
        'Distance ${u.distance}',
        'Average trip ${u.distance}',
        'Average trip minutes',
        'Average road speed ${u.speed}',
        'Extra travel time %',
        'Public transport %',
        'CO2 estimate kg',
      ];

  static num? _measure(double? km, Units u) => km == null ? null : _round(u.of(km));

  static List<Object?> _row(TravelTotals t, Units u) => [
        t.hasData ? t.trips : null,
        t.hasData ? _measure(t.km, u) : null,
        _measure(t.avgKm, u),
        _round(t.avgMinutes),
        _measure(t.speedKmh, u),
        _percent(t.delay),
        _percent(t.publicShare),
        t.hasData ? _round(t.co2Kg) : null,
      ];

  static ReportTable areas(List<AreaTraffic> all, RegionConfig region) => ReportTable(region.smallest.many, [
        region.smallest.title,
        ..._totals(region.units),
        'Congestion',
        'Trips in',
        'Trips out',
      ], [
        for (final a in all) [a.area.name, ..._row(a.totals, region.units), a.level?.label, a.inbound, a.outbound],
      ]);

  static ReportTable hours(MobilitySummary s) => ReportTable('hours', const [
        'Hour starting',
        'Trips',
      ], [
        for (var h = 0; h < 24; h++) ['${'$h'.padLeft(2, '0')}:00', s.hourly[h] == 0 ? null : s.hourly[h]],
      ]);

  static ReportTable days(MobilitySummary s) => ReportTable('days', const [
        'Date',
        'Trips',
      ], [
        for (final d in s.dailyTrips) [DateFormat('yyyy-MM-dd').format(d.key), d.value],
      ]);

  static ReportTable modes(MobilitySummary s) => ReportTable('modes', const [
        'Transport',
        'Share of trips %',
      ], [
        for (final e in s.modeShare.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          [e.key.label, _round(e.value * 100)],
      ]);

  static ReportTable flows(MobilitySummary s, Region region) => ReportTable('origin-destination', [
        'Origin area',
        'Destination area',
        'Origin zone',
        'Destination zone',
        'Trips',
        'Main transport',
        'Average ${region.config.units.distance}',
      ], [
        for (final p in s.topOd)
          [
            region.nameOf(p.origin),
            region.nameOf(p.destination),
            p.origin.id,
            p.destination.id,
            p.trips,
            p.dominantMode.label,
            _measure(p.avgKm, region.config.units),
          ],
      ]);

  static ReportTable months(List<(DateTime, TravelTotals)> all, RegionConfig region) => ReportTable('months', [
        'Month',
        ..._totals(region.units),
      ], [
        for (final (month, totals) in all) [DateFormat('yyyy-MM').format(month), ..._row(totals, region.units)],
      ]);
}

/// "1 Dec to 27 Dec 2026, weekdays, evening (5 pm to 9 pm)".
String describeFilter(TrafficFilter f, DateTime now) {
  final (from, until) = f.range(now);
  final to = DateTime(until.year, until.month, until.day - 1);
  final full = DateFormat('d MMM y');
  final dates = from == to ? full.format(to) : '${DateFormat(from.year == to.year ? 'd MMM' : 'd MMM y').format(from)} to ${full.format(to)}';
  final hour = f.hour;
  return [
    dates,
    switch (f.dayKind) { DayKind.all => 'all days', DayKind.weekday => 'weekdays', DayKind.weekend => 'weekends' },
    hour != null
        ? '${hourLabel(hour)} to ${hourLabel(hour + 1)}'
        : f.dayPart == DayPart.all
            ? 'all day'
            : '${f.dayPart.label.toLowerCase()} (${f.dayPart.hours})',
  ].join(', ');
}

/// "8 am". 24 reads as midnight.
String hourLabel(int hour) {
  final h = hour % 24;
  return '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'am' : 'pm'}';
}
