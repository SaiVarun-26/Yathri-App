import 'package:flutter/foundation.dart';

import 'anonymous_trip_summary.dart';

/// Part of the day, by the hour a trip started.
enum DayPart {
  all('All day', '12 am to 12 am'),
  morning('Morning', '6 am to 12 pm'),
  afternoon('Afternoon', '12 pm to 5 pm'),
  evening('Evening', '5 pm to 9 pm'),
  night('Night', '9 pm to 6 am');

  const DayPart(this.label, this.hours);
  final String label;
  final String hours;

  bool contains(int hour) => switch (this) {
        DayPart.all => true,
        DayPart.morning => hour >= 6 && hour < 12,
        DayPart.afternoon => hour >= 12 && hour < 17,
        DayPart.evening => hour >= 17 && hour < 21,
        DayPart.night => hour >= 21 || hour < 6,
      };
}

enum DayKind {
  all('All days'),
  weekday('Weekday'),
  weekend('Weekend');

  const DayKind(this.label);
  final String label;

  bool contains(int weekday) => switch (this) {
        DayKind.all => true,
        DayKind.weekday => weekday <= DateTime.friday,
        DayKind.weekend => weekday > DateTime.friday,
      };
}

enum DateWindow {
  today('Today'),
  week('7 days'),
  month('30 days'),
  custom('Custom');

  const DateWindow(this.label);
  final String label;
}

/// What the planner is looking at. Applies to every page of the portal.
@immutable
class TrafficFilter {
  const TrafficFilter({
    this.dayPart = DayPart.all,
    this.dayKind = DayKind.all,
    this.window = DateWindow.month,
    this.customFrom,
    this.customTo,
  });

  /// The portal always has this many days loaded, so switching between the
  /// presets is instant.
  static const presetDays = 30;

  final DayPart dayPart;
  final DayKind dayKind;
  final DateWindow window;

  /// First and last day, inclusive, when [window] is [DateWindow.custom].
  final DateTime? customFrom;
  final DateTime? customTo;

  TrafficFilter copyWith({DayPart? dayPart, DayKind? dayKind}) => TrafficFilter(
        dayPart: dayPart ?? this.dayPart,
        dayKind: dayKind ?? this.dayKind,
        window: window,
        customFrom: customFrom,
        customTo: customTo,
      );

  TrafficFilter withWindow(DateWindow window, {DateTime? from, DateTime? to}) => TrafficFilter(
        dayPart: dayPart,
        dayKind: dayKind,
        window: window,
        customFrom: from,
        customTo: to,
      );

  /// Start (inclusive) and end (exclusive) of the chosen dates.
  (DateTime, DateTime) range(DateTime now) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    DateTime back(int days) => DateTime(now.year, now.month, now.day - days + 1);
    final from = customFrom;
    final to = customTo;
    return switch (window) {
      DateWindow.today => (back(1), tomorrow),
      DateWindow.week => (back(7), tomorrow),
      DateWindow.custom when from != null && to != null => (
          DateTime(from.year, from.month, from.day),
          DateTime(to.year, to.month, to.day + 1),
        ),
      DateWindow.month || DateWindow.custom => (back(presetDays), tomorrow),
    };
  }

  List<AnonymousTripSummary> apply(List<AnonymousTripSummary> trips, DateTime now) {
    final (from, to) = range(now);
    return [
      for (final t in trips)
        if (!t.hourStart.isBefore(from) &&
            t.hourStart.isBefore(to) &&
            dayPart.contains(t.hour) &&
            dayKind.contains(t.weekday))
          t,
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is TrafficFilter &&
      other.dayPart == dayPart &&
      other.dayKind == dayKind &&
      other.window == window &&
      other.customFrom == customFrom &&
      other.customTo == customTo;

  @override
  int get hashCode => Object.hash(dayPart, dayKind, window, customFrom, customTo);
}
