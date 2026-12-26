import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/data/pdf_writer.dart';
import 'package:yathri/features/government/domain/district_traffic.dart';
import 'package:yathri/features/government/domain/mobility_analytics.dart';
import 'package:yathri/features/government/domain/report_tables.dart';
import 'package:yathri/features/government/domain/traffic_filter.dart';

import '../fixtures.dart';

void main() {
  test('CSV quotes what needs quoting and leaves hidden figures blank', () {
    const table = ReportTable('t', ['Name', 'Trips'], [
      ['Salem, 4 km S', 12],
      ['A "quoted" name', null],
    ]);
    expect(table.toCsv(), '\uFEFFName,Trips\r\n"Salem, 4 km S",12\r\n"A ""quoted"" name",\r\n');
  });

  test('exports never reveal a group under five trips', () {
    final trips = [
      for (var i = 0; i < 6; i++) summary(),
      for (var i = 0; i < 4; i++) summary(from: salem, to: salem),
    ];
    final districts = ReportTables.districts(DistrictTrafficBuilder.build(trips, CongestionModel.learn(trips)));
    List<Object?> row(String name) => districts.rows.firstWhere((r) => r.first == name);
    expect(row('Chennai')[1], 6);
    expect(row('Salem').skip(1), everyElement(isNull));

    final summary10 = const MobilityAnalytics().summarise(trips);
    expect(ReportTables.flows(summary10).rows, hasLength(1));
  });

  test('describes the filter in words', () {
    final now = DateTime(2026, 12, 27, 15);
    const filter = TrafficFilter();
    expect(describeFilter(filter, now), '28 Nov to 27 Dec 2026, all days, all day');
    expect(describeFilter(filter.withWindow(DateWindow.today).withHour(8), now), '27 Dec 2026, all days, 8 am to 9 am');
  });

  test('PDF has a correct cross-reference table', () {
    final pdf = PdfWriter()
      ..addPage()
      ..text('Trips (all) – CO₂', 40, 40)
      ..addPage()
      ..footers();
    final text = latin1.decode(pdf.save(title: 'Test'));
    expect(text, startsWith('%PDF-1.4'));
    expect(text, contains(r'Trips \(all\) ' '\u0096 CO2'));
    expect(text, contains('Page 2 of 2'));
    final table = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(text)![1]!);
    expect(text.substring(table), startsWith('xref\n0 10\n'));
    final entries = RegExp(r'^(\d{10}) 00000 n', multiLine: true).allMatches(text).toList();
    for (var i = 0; i < entries.length; i++) {
      expect(text.substring(int.parse(entries[i][1]!)), startsWith('${i + 1} 0 obj'));
    }
  });
}
