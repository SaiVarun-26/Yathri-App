import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/government/data/gov_trip_uploader.dart';
import 'package:yathri/features/government/domain/data_source.dart';
import 'package:yathri/features/government/domain/region.dart';
import 'package:yathri/features/government/presentation/admin_dashboard.dart';
import 'package:yathri/features/government/presentation/portal_theme.dart';
import 'package:yathri/features/government/presentation/widgets/latest_trip_panel.dart';
import 'package:yathri/features/government/providers/admin_providers.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';
import 'package:yathri/features/government/services/government_sharing_service.dart';
import 'package:yathri/features/transparency/data/transparency_repository.dart';

import '../fake_database.dart';
import '../fixtures.dart';

class _Officer extends Fake implements User {}

void main() {
  late FakeDatabase db;
  late Region region;
  setUpAll(() async => region = await loadRegion(tamilNadu));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = FakeDatabase();
  });

  Future<void> open(WidgetTester tester, {bool signedIn = true, VoidCallback? onLeave}) async {
    tester.view
      ..physicalSize = const Size(1440, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        startSourceProvider.overrideWithValue(DataSource.sample),
        regionProvider.overrideWithValue(region),
        portalDatabaseProvider.overrideWithValue(db),
        adminUserProvider.overrideWith((ref) => Stream.value(_Officer())),
      ],
      child: MaterialApp(
        theme: PortalTheme.data,
        home: AdminDashboard(signedIn: signedIn, onLeave: onLeave),
      ),
    ));
    await tester.pump();
  }

  /// A finished journey, through the citizen app's own sharing service.
  Future<void> travel(WidgetTester tester, int journeys) async {
    await tester.runAsync(() async {
      for (var i = 0; i < journeys; i++) {
        await GovernmentSharingService(
          transparency: TransparencyRepository(),
          uploader: FirebaseGovTripUploader(db),
        ).process(trip(start: DateTime.now().toUtc()), consented: true);
      }
    });
    // New trips are shown at most every three seconds.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));
  }

  Finder inPanel(String text) => find.descendant(of: find.byType(LatestTripPanel), matching: find.text(text));

  testWidgets('an officer flips the switch and sees real trips arrive without a refresh', (tester) async {
    await open(tester);
    expect(find.text('Viewing Sample Data'), findsOneWidget);
    expect(find.byType(LatestTripPanel), findsNothing);
    expect(db.listening, isEmpty);

    await tester.tap(find.text('Live Data'));
    await tester.pump();
    expect(find.text('Viewing Sample Data'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('No trips have been received yet.'), findsOneWidget);
    expect(find.text('Waiting for first trip…'), findsOneWidget);

    await travel(tester, 1);
    expect(find.text('Connected to Live Data'), findsOneWidget);
    expect(find.text('No trips have been received yet.'), findsNothing);
    final (path, _) = db.writes.single;
    for (final detail in ['Guindy', 'Velachery', 'Bus', '8.5 km', '20 min', 'Tamil Nadu', 'Citizen App', path.split('/').last]) {
      expect(inPanel(detail), findsOneWidget, reason: detail);
    }
    expect(inPanel('Before this page connected'), findsNothing);
    expect(find.textContaining('1300_8021'), findsNothing, reason: 'a zone id is a rounded position');

    await travel(tester, 5);
    expect(find.text('51 km'), findsOneWidget, reason: 'six trips of 8.5 km');

    await tester.tap(find.text('Analytics'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('51 km'), findsOneWidget);
    await travel(tester, 2);
    expect(find.text('68 km'), findsOneWidget, reason: 'the open page follows');

    await tester.tap(find.text('Sample Data'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Viewing Sample Data'), findsOneWidget);
    expect(find.text('68 km'), findsNothing);
    expect(db.listening, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('live data asks for an account first', (tester) async {
    var left = false;
    await open(tester, signedIn: false, onLeave: () => left = true);
    await tester.tap(find.text('Live Data'));
    await tester.pump();
    expect(left, isTrue);
    expect(find.text('Viewing Sample Data'), findsOneWidget);
    expect(db.listening, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
