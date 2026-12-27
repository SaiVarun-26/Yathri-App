import 'package:flutter/foundation.dart';

import 'anonymous_trip_summary.dart';
import 'area_traffic.dart';
import 'region.dart';

/// How busy one area has been over the last seven days.
@immutable
class AreaTrend {
  const AreaTrend(this.days, this.change);

  /// Trips on each of the last seven days, oldest first, today included. Days
  /// under the privacy minimum are 0.
  final List<int> days;

  /// Today's finished hours against the same hours of yesterday: 0.05 is 5%
  /// more. Null when either has too few trips.
  final double? change;

  factory AreaTrend.of(
    List<AnonymousTripSummary> trips,
    Region region,
    Area area,
    DateTime now, {
    int minGroupSize = 5,
  }) {
    final days = List<int>.filled(7, 0);
    var today = 0;
    var yesterday = 0;
    final first = DateTime(now.year, now.month, now.day - 6);
    for (final t in trips) {
      if (t.hourStart.isBefore(first) || !AreaTrafficBuilder.touches(region, t, area)) continue;
      // Counted between midnights, so a day of 23 or 25 hours is still a day.
      final back = DateTime.utc(now.year, now.month, now.day)
          .difference(DateTime.utc(t.hourStart.year, t.hourStart.month, t.hourStart.day))
          .inDays;
      if (back < 0) continue;
      days[6 - back]++;
      if (t.hour < now.hour) {
        if (back == 0) today++;
        if (back == 1) yesterday++;
      }
    }
    return AreaTrend(
      [for (final n in days) n < minGroupSize ? 0 : n],
      today < minGroupSize || yesterday < minGroupSize ? null : today / yesterday - 1,
    );
  }
}
