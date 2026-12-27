import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/core/utils/local_clock.dart';
import 'package:yathri/features/government/data/anonymous_trip_summary_dto.dart';
import 'package:yathri/features/government/domain/anonymous_trip_summary.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/trips/data/trip_dto.dart';

import '../fixtures.dart';

/// Guards the privacy promise. If one of these fails, the change under test
/// sends the Government something it must never receive.
void main() {
  group('what the Government receives', () {
    final clock = tamilNadu.clock;
    final json = AnonymousTripSummaryDto.toJson(AnonymousTripSummary.fromTrip(trip(), clock), clock);

    test('is exactly six fields', () {
      expect(json.keys.toSet(), {'originZone', 'destinationZone', 'mode', 'distanceKm', 'hour', 'durationMin'});
    });

    test('is rounded', () {
      expect(json['distanceKm'], 8.5); // 8.26 km
      expect(json['durationMin'], 20); // 22 min 40 s
      expect(json['hour'], DateTime.utc(2026, 12, 27, 3, 30).millisecondsSinceEpoch); // 9 am in India
    });

    test('has no trip id, coordinate, exact time or speed', () {
      final text = jsonEncode(json);
      final t = trip();
      expect(text, isNot(contains(t.id)));
      expect(text, isNot(contains('13.008')));
      expect(text, isNot(contains('80.213')));
      expect(text, isNot(contains('${t.startTime.millisecondsSinceEpoch}')));
      expect(text, isNot(contains('13.7')));
    });

    test('reads back unchanged', () {
      final back = AnonymousTripSummaryDto.fromJson(json, clock);
      expect(back.originZone, guindy);
      expect(back.destinationZone, velachery);
      expect(back.hour, 9);
      expect(back.weekday, DateTime.sunday);
      expect(AnonymousTripSummaryDto.toJson(back, clock), json);
    });
  });

  test('hours and days follow local time in the region', () {
    final s = AnonymousTripSummary.fromTrip(trip(start: DateTime.utc(2026, 12, 26, 19)), tamilNadu.clock);
    expect(s.hourStart, DateTime(2026, 12, 27)); // half past midnight on Sunday
    expect(s.weekday, DateTime.sunday);

    // A later client may keep another time: 19:00 UTC is 11 pm in the Gulf.
    const gulf = LocalClock(Duration(hours: 4), 'Gulf time');
    final other = AnonymousTripSummary.fromTrip(trip(start: DateTime.utc(2026, 12, 26, 19)), gulf);
    expect(other.hourStart, DateTime(2026, 12, 26, 23));
    expect(AnonymousTripSummaryDto.toJson(other, gulf)['hour'], DateTime.utc(2026, 12, 26, 19).millisecondsSinceEpoch);
  });

  test('the private cloud backup leaves out the route', () {
    final dto = TripDto.fromDomain(trip());
    expect(dto.toRemoteJson().containsKey('route'), isFalse);
    expect(dto.toLocalJson()['route'], hasLength(2));
  });
}
