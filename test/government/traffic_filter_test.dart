import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/government/domain/traffic_filter.dart';

import '../fixtures.dart';

void main() {
  final now = DateTime(2026, 12, 27, 15); // a Sunday

  test('every hour belongs to exactly one part of the day', () {
    final parts = DayPart.values.where((p) => p != DayPart.all);
    for (var h = 0; h < 24; h++) {
      expect(parts.where((p) => p.contains(h)), hasLength(1), reason: 'hour $h');
    }
  });

  test('every day is either a weekday or a weekend', () {
    for (var d = DateTime.monday; d <= DateTime.sunday; d++) {
      expect(DayKind.weekday.contains(d), isNot(DayKind.weekend.contains(d)));
    }
    expect(DayKind.weekend.contains(DateTime.saturday), isTrue);
    expect(DayKind.weekend.contains(DateTime.friday), isFalse);
  });

  test('date presets include today', () {
    const filter = TrafficFilter();
    expect(filter.withWindow(DateWindow.today).range(now), (DateTime(2026, 12, 27), DateTime(2026, 12, 28)));
    expect(filter.withWindow(DateWindow.week).range(now), (DateTime(2026, 12, 21), DateTime(2026, 12, 28)));
    expect(filter.range(now), (DateTime(2026, 11, 28), DateTime(2026, 12, 28)));
  });

  test('a custom range includes its last day', () {
    final filter = const TrafficFilter()
        .withWindow(DateWindow.custom, from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 2));
    final trips = [
      summary(at: DateTime(2026, 11, 30, 23)),
      summary(at: DateTime(2026, 12, 1)),
      summary(at: DateTime(2026, 12, 2, 23)),
      summary(at: DateTime(2026, 12, 3)),
    ];
    expect(filter.apply(trips, now).map((t) => t.hourStart.day), [1, 2]);
  });

  test('an hour and a part of the day replace each other', () {
    final hour = const TrafficFilter().withDayPart(DayPart.morning).withHour(18);
    expect([for (var h = 0; h < 24; h++) if (hour.containsHour(h)) h], [18]);
    expect(hour.withDayKind(DayKind.weekend).hour, 18);
    final evening = hour.withDayPart(DayPart.evening);
    expect([for (var h = 0; h < 24; h++) if (evening.containsHour(h)) h], [17, 18, 19, 20]);
    expect(hour.withHour(null), const TrafficFilter());
  });

  test('filters combine', () {
    final filter = const TrafficFilter().withDayPart(DayPart.evening).withDayKind(DayKind.weekend);
    final wanted = summary(at: DateTime(2026, 12, 26, 18)); // Saturday evening
    expect(
      filter.apply([
        wanted,
        summary(at: DateTime(2026, 12, 26, 9)), // Saturday morning
        summary(at: DateTime(2026, 12, 25, 18)), // Friday evening
      ], now),
      [wanted],
    );
  });
}
