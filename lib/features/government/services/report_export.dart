import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../data/pdf_writer.dart';
import '../domain/district_traffic.dart';
import '../domain/mobility_analytics.dart';
import '../domain/report_tables.dart';
import '../domain/travel_totals.dart';

/// Everything the printed report covers.
@immutable
class ReportData {
  const ReportData({
    required this.filter,
    required this.createdAt,
    required this.totals,
    required this.summary,
    required this.weekday,
    required this.weekend,
    required this.districts,
    required this.months,
    required this.sample,
  });

  /// In words, from [describeFilter].
  final String filter;
  final DateTime createdAt;
  final TravelTotals totals;
  final MobilitySummary summary;
  final TravelTotals weekday;
  final TravelTotals weekend;
  final List<DistrictTraffic> districts;
  final List<(DateTime, TravelTotals)> months;
  final bool sample;
}

abstract final class ReportExport {
  static Future<void> csv(ReportTable table, DateTime when) =>
      _save(utf8.encode(table.toCsv()), 'yathri-${table.name}-${_stamp(when)}.csv', 'text/csv');

  static Future<void> pdf(ReportData data) =>
      _save(buildPdf(data), 'yathri-report-${_stamp(data.createdAt)}.pdf', 'application/pdf');

  static String _stamp(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  static Future<void> _save(Uint8List bytes, String name, String type) async {
    final file = XFile.fromData(bytes, name: name, mimeType: type);
    if (kIsWeb) return file.saveTo(name); // an ordinary browser download
    await SharePlus.instance.share(ShareParams(files: [file], fileNameOverrides: [name]));
  }

  static const _left = 40.0;
  static const _right = PdfWriter.width - 40;
  static const _muted = 0x5A6456;
  static const _green = 0x2F5D3A;

  static Uint8List buildPdf(ReportData d) {
    final pdf = PdfWriter()..addPage();
    final count = NumberFormat.decimalPattern('en_IN');
    var y = 52.0;

    void heading(String s) {
      y += 20;
      pdf.text(s, _left, y, size: 11, bold: true);
      y += 8;
    }

    pdf.text('Tamil Nadu mobility report', _left, y, size: 18, bold: true);
    y += 16;
    pdf.text(d.filter, _left, y, size: 10, colour: _muted);
    y += 13;
    pdf.text('Created ${DateFormat('d MMM y, h:mm a').format(d.createdAt)} with Yathri', _left, y, colour: _muted);
    if (d.sample) {
      y += 15;
      pdf.text('SAMPLE DATA, NOT REAL TRIPS', _left, y, size: 10, bold: true, colour: 0x9B1C1C);
    }
    y += 12;
    pdf.line(_left, _right, y);

    // Headline figures, four to a row.
    final t = d.totals;
    final figures = [
      (t.hasData ? count.format(t.trips) : 'Under 5', 'Trips'),
      ('${count.format(t.km.round())} km', 'Distance travelled'),
      (minutesText(t.avgMinutes), 'Average trip'),
      (t.speedKmh == null ? '–' : '${t.speedKmh!.round()} km/h', 'Average road speed'),
      (percentText(t.delay, plus: true), 'Extra travel time'),
      (d.summary.peakHours.isEmpty ? '–' : d.summary.peakHours.map(hourLabel).join(', '), 'Peak hours'),
      (percentText(t.publicShare), 'Public transport'),
      (co2Text(t.co2Kg), 'CO₂ estimate'),
    ];
    y += 24;
    for (var i = 0; i < figures.length; i++) {
      final x = _left + (i % 4) * (_right - _left) / 4;
      final row = y + (i ~/ 4) * 36;
      pdf
        ..text(figures[i].$1, x, row, size: 13, bold: true)
        ..text(figures[i].$2, x, row + 12, size: 8, colour: _muted);
    }
    y += 64;

    heading('Trips by hour');
    final top = d.summary.hourly.fold<int>(1, (a, b) => b > a ? b : a);
    final step = (_right - _left) / 24;
    for (var h = 0; h < 24; h++) {
      final tall = 70 * d.summary.hourly[h] / top;
      pdf.box(_left + h * step + 1, y + 70 - tall, step - 2, tall,
          d.summary.peakHours.contains(h) ? 0xD9622B : 0x9DB3A1);
      if (h % 3 == 0) pdf.text(hourLabel(h), _left + h * step, y + 82, size: 7.5, colour: _muted);
    }
    pdf.line(_left, _right, y + 70);
    y += 92;

    heading('How people travel');
    for (final e in d.summary.modeShare.entries.toList()..sort((a, b) => b.value.compareTo(a.value))) {
      y += 13;
      pdf
        ..text(e.key.label, _left, y)
        ..box(_left + 90, y - 7, 340 * e.value, 7, _green)
        ..text(percentText(e.value), _right, y, right: true);
    }
    y += 6;

    heading('Weekdays and weekends');
    y = _table(pdf, y, const ['', ..._columns], [
      ['Monday to Friday', ..._row(d.weekday)],
      ['Saturday and Sunday', ..._row(d.weekend)],
    ]);

    if (d.months.length > 1) {
      heading('Monthly trend');
      y = _table(pdf, y, const ['Month', ..._columns], [
        for (final (month, totals) in d.months) [DateFormat('MMM y').format(month), ..._row(totals)],
      ]);
    }

    heading('Districts, busiest first');
    final shown = d.districts.where((x) => x.hasData).toList();
    y = _table(pdf, y, const ['District', ..._columns], [
      for (final x in shown) [x.district.name, ..._row(x.totals)],
    ]);
    if (shown.length < d.districts.length) {
      y += 14;
      if (y > PdfWriter.height - 60) {
        pdf.addPage();
        y = 60;
      }
      pdf.text('${d.districts.length - shown.length} districts had fewer than 5 trips and are not listed.', _left, y,
          colour: _muted);
    }

    return (pdf..footers()).save(title: 'Tamil Nadu mobility report');
  }

  static const _columns = ['Trips', 'Avg km', 'Avg min', 'Road km/h', 'Extra time', 'Public', 'CO₂'];

  static List<String> _row(TravelTotals t) => !t.hasData
      ? const ['Under 5', '–', '–', '–', '–', '–', '–']
      : [
          NumberFormat.decimalPattern('en_IN').format(t.trips),
          t.avgKm!.toStringAsFixed(1),
          t.avgMinutes == null ? '–' : '${t.avgMinutes!.round()}',
          t.speedKmh == null ? '–' : '${t.speedKmh!.round()}',
          percentText(t.delay, plus: true),
          percentText(t.publicShare),
          co2Text(t.co2Kg),
        ];

  /// Draws a table, starting new pages as needed. Returns where it ended.
  static double _table(PdfWriter pdf, double top, List<String> columns, List<List<String>> rows) {
    var y = top;
    double edge(int column) => _left + 130 + (column) * (_right - _left - 130) / (columns.length - 1);
    void header() {
      y += 12;
      for (var i = 0; i < columns.length; i++) {
        pdf.text(columns[i], i == 0 ? _left : edge(i), y, size: 8, colour: _muted, right: i > 0);
      }
      pdf.line(_left, _right, y + 4);
      y += 4;
    }

    if (y > PdfWriter.height - 100) {
      pdf.addPage();
      y = 40;
    }
    header();
    for (final row in rows) {
      if (y > PdfWriter.height - 62) {
        pdf.addPage();
        y = 40;
        header();
      }
      y += 13;
      for (var i = 0; i < row.length; i++) {
        pdf.text(row[i], i == 0 ? _left : edge(i), y, right: i > 0);
      }
    }
    return y + 4;
  }
}

/// "42 min", "1 h 5 min".
String minutesText(double? minutes) {
  if (minutes == null) return '–';
  final m = minutes.round();
  return m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
}

String percentText(double? share, {bool plus = false}) =>
    share == null ? '–' : '${plus ? '+' : ''}${(share * 100).round()}%';

/// Kilograms, or tonnes once there is one.
String co2Text(double kg) => kg <= 0
    ? '–'
    : kg < 1000
        ? '${kg.round()} kg'
        : '${(kg / 1000).toStringAsFixed(kg < 10000 ? 1 : 0)} t';
