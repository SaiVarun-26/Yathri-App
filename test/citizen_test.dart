import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/analytics/domain/alternatives.dart';
import 'package:yathri/features/analytics/domain/eco_score.dart';
import 'package:yathri/features/analytics/domain/travel_analytics.dart';
import 'package:yathri/features/fuel/domain/fuel_profile.dart';
import 'package:yathri/features/milestones/domain/milestone_card.dart';
import 'package:yathri/features/places/data/places_repository.dart';
import 'package:yathri/features/places/domain/place_book.dart';
import 'package:yathri/features/places/providers/places_providers.dart';
import 'package:yathri/features/reminders/domain/smart_reminders.dart';
import 'package:yathri/features/rewards/domain/rewards.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';
import 'package:yathri/features/trips/domain/trip.dart';
import 'package:yathri/features/trips/domain/zone.dart';
import 'package:yathri/features/trips/providers/trip_providers.dart';

import 'fixtures.dart';

Trip ride(
  DateTime start, {
  Zone? from,
  Zone? to,
  TransportMode mode = TransportMode.car,
  double km = 10,
}) =>
    Trip(
      id: '$start$mode',
      startTime: start,
      endTime: start.add(const Duration(minutes: 30)),
      mode: mode,
      modeConfidence: 0.9,
      distanceMeters: km * 1000,
      maxSpeedMps: 12,
      movingSeconds: 1500,
      route: const [],
      originZone: from ?? guindy,
      destinationZone: to ?? egmore,
      costInr: mode.estimateCost(km),
    );

void main() {
  // A Wednesday.
  final now = DateTime(2026, 12, 23, 12);
  const profile = FuelProfile();

  group('naming places', () {
    test('a name given while area names are being looked up is kept', () async {
      SharedPreferences.setMockInitialValues({});
      final area = Completer<String?>();
      final app = ProviderContainer(overrides: [
        tripListProvider.overrideWithValue([ride(now)]),
        areaLookupProvider.overrideWithValue((_) => area.future),
      ]);
      addTearDown(app.dispose);
      app.listen(placesProvider, (_, _) {});
      await app.read(placesProvider.future);

      final places = app.read(placesProvider.notifier);
      final lookup = places.geocodeMissing([egmore]);
      await places.rename(guindy, 'Hostel');
      area.complete('Egmore');
      await lookup;

      for (final book in [app.read(placesProvider).value!, await PlacesRepository().load()]) {
        expect(book.labels, {guindy.id: 'Hostel'});
        expect(book.geocoded, {egmore.id: 'Egmore'});
      }
    });

    test('there is one Home, and it stays home whatever it is called', () {
      final routine = {guindy.id: PlaceInference.home};
      final moved = PlaceNamer(book: PlaceBook(labels: {velachery.id: 'Home'}), inferred: routine);
      expect([moved.isHome(velachery), moved.isHome(guindy)], [true, false]);
      expect(moved.name(guindy), PlaceNamer.unnamed);

      final renamed = PlaceNamer(book: PlaceBook(labels: {guindy.id: 'Hostel'}), inferred: routine);
      expect(renamed.isHome(guindy), isTrue);
      expect(renamed.name(guindy), 'Hostel');
    });
  });

  test('a trip whose mode is unknown claims no savings, points or streak', () {
    final t = ride(now, mode: TransportMode.unknown);
    expect(t.co2SavedGrams, 0);
    expect(EcoScore.of([t]), isNull);
    expect(TravelAnalytics.savedVersusCar([t], profile), 0);
    expect(RewardsEngine.pointsForTrip(t), 0);
    expect(RewardsEngine.streaks([t], now), (0, 0));
  });

  test('the week card and the Insights page agree on money saved', () {
    final trips = [
      ride(DateTime(2026, 12, 21, 9), mode: TransportMode.bus),
      ride(DateTime(2026, 12, 22, 9), mode: TransportMode.auto),
    ];
    const thirsty = FuelProfile(carKmpl: 9, configured: true);
    expect(
      MilestoneGenerator.weekly(trips, now, thirsty)!.moneySavedInr,
      TravelAnalytics.savedVersusCar(trips, thirsty),
    );
  });

  test('the metro is suggested only where there is one', () {
    List<TransportMode> swaps(Zone from, Zone to) => [
          for (final s in Alternatives.forMonth(
            [for (var d = 1; d <= 4; d++) ride(DateTime(2026, 12, d, 9), from: from, to: to, km: 14)],
            (t) => 300,
          ))
            s.to,
        ];
    expect(swaps(guindy, egmore), contains(TransportMode.metro));
    expect(swaps(salem, Zone.fromLatLng(11.75, 78.2)), [TransportMode.bus]);
  });

  test('says "running late" only once you are clearly past your usual time', () {
    final history = [for (final d in [16, 17, 18, 21, 22]) ride(DateTime(2026, 12, d, 9))];
    ReminderKind? at(int hour, int minute) =>
        SmartReminderEngine.remindersFor(history, DateTime(2026, 12, 23, hour, minute)).firstOrNull?.kind;
    expect(at(7, 30), isNull);
    expect(at(8, 30), ReminderKind.upcoming);
    expect(at(9, 5), ReminderKind.upcoming);
    expect(at(9, 15), ReminderKind.runningLate);
    expect(at(10, 0), isNull);
    expect(at(11, 0), ReminderKind.missed);
  });
}
