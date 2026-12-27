import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/core/geo/base_map.dart';
import 'package:yathri/features/government/data/gov_trip_uploader.dart';
import 'package:yathri/features/government/data/region_loader.dart';
import 'package:yathri/features/government/domain/region_config.dart';
import 'package:yathri/features/government/presentation/portal_gate.dart';
import 'package:yathri/features/government/presentation/portal_theme.dart';
import 'package:yathri/features/government/regions/sri_lanka.dart';
import 'package:yathri/features/government/regions/tamil_nadu.dart';

import '../fake_auth.dart';
import '../fake_database.dart';
import '../fixtures.dart';

const reading = ['dashboard.read', 'analytics.read', 'heatmap.read'];

Map<String, dynamic> profile(String country, String region, String government, [List<String> permissions = reading]) => {
      'role': 'government',
      'country': country,
      'region': region,
      'displayName': government,
      'permissions': permissions,
    };

/// The real sign-in page, gate and dashboard on a stand-in Firebase.
void main() {
  late FakeDatabase db;
  late FakeAuth auth;
  late FakeAccount kumar;
  late FakeAccount perera;

  setUpAll(() async {
    await loadRegion(tamilNadu);
    await loadRegion(sriLanka);
  });
  setUp(() async {
    BaseMap.online = false;
    db = FakeDatabase();
    kumar = FakeAccount('kumar@tn.example', displayName: 'S. Kumar', claims: profile('India', 'Tamil Nadu', 'Tamil Nadu Transport Authority'));
    perera = FakeAccount('perera@lk.example', displayName: 'N. Perera', claims: profile('Sri Lanka', 'National', 'Sri Lanka Transport Authority'));
    auth = FakeAuth([
      kumar,
      perera,
      FakeAccount('citizen@example.com'),
      FakeAccount('kerala@kl.example', claims: profile('India', 'Kerala', 'Kerala Transport Department')),
      FakeAccount('new@tn.example', claims: profile('India', 'Tamil Nadu', 'Tamil Nadu Transport Authority', ['heatmap.read'])),
    ]);
    Future<void> trips(RegionConfig region, int n) async {
      final now = region.clock.now();
      for (var i = 0; i < n; i++) {
        await FirebaseGovTripUploader(db).upload(
          region,
          region == sriLanka
              ? summary(from: colombo, to: colombo, km: 10, at: DateTime(now.year, now.month, now.day, now.hour))
              : summary(km: 10, at: DateTime(now.year, now.month, now.day, now.hour)),
        );
      }
    }

    await trips(tamilNadu, 6);
    await trips(sriLanka, 7);
    db.asked.clear();
  });

  Future<void> open(WidgetTester tester) async {
    // Tests draw text in a font about twice as wide as Inter.
    tester.view
      ..physicalSize = const Size(2880, 4800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: PortalTheme.data,
      home: PortalGate(auth: auth, database: () => db),
    ));
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    // Reading a map file takes real time, and each step after it a frame.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> signIn(WidgetTester tester, String email, [String password = 'right']) async {
    await tester.enterText(find.byType(TextField).first, email);
    await tester.enterText(find.byType(TextField).last, password);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await settle(tester);
  }

  Future<void> signOut(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.account_circle_outlined));
    await settle(tester);
    await tester.tap(find.text('Sign out'));
    await settle(tester);
  }

  Finder field(String label, String value) => find.text('$label  $value', findRichText: true);

  testWidgets('only the right details get in, and each officer sees only their own region', (tester) async {
    await open(tester);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(find.textContaining('ample'), findsNothing, reason: 'no way in without an account');

    await signIn(tester, 'kumar@tn.example', 'wrong');
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    await signIn(tester, 'nobody@tn.example');
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    await signIn(tester, 'not-an-address');
    expect(find.text('That email address is not valid.'), findsOneWidget);
    expect(db.asked, isEmpty);

    await signIn(tester, ' kumar@tn.example ');
    for (final (label, value) in [
      ('Officer', 'S. Kumar'),
      ('Government', 'Tamil Nadu Transport Authority'),
      ('Region', 'Tamil Nadu'),
      ('Country', 'India'),
      ('Role', 'Government officer'),
      ('Environment', 'Development'),
    ]) {
      expect(field(label, value), findsOneWidget, reason: label);
    }
    expect(find.text('Viewing Sample Data'), findsOneWidget);
    expect(db.asked, isEmpty, reason: 'sample data reads nothing');

    await tester.tap(find.text('Live Data'));
    await settle(tester);
    expect(find.text('Connected to Live Data'), findsOneWidget);
    expect(find.text('60 km'), findsOneWidget, reason: 'six trips of 10 km');
    expect(db.asked.where((p) => p.startsWith('regions/')), everyElement(startsWith('regions/india_tamil-nadu/')));
    expect(db.listening, isNotEmpty);

    await signOut(tester);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(auth.currentUser, isNull);
    expect(db.listening, isEmpty);
    expect(find.text('kumar@tn.example'), findsNothing);

    db.asked.clear();
    await signIn(tester, 'perera@lk.example');
    expect(field('Government', 'Sri Lanka Transport Authority'), findsOneWidget);
    expect(field('Region', 'National'), findsOneWidget);
    await tester.tap(find.text('Live Data'));
    await settle(tester);
    expect(find.text('70 km'), findsOneWidget, reason: 'seven trips of 10 km');
    expect(db.asked.where((p) => p.startsWith('regions/')), everyElement(startsWith('regions/sri-lanka/')));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an account without a government profile gets a reason, not a dashboard', (tester) async {
    await open(tester);
    for (final (email, title) in [
      ('citizen@example.com', 'No access to this portal'),
      ('kerala@kl.example', 'No dashboard for this region'),
      ('new@tn.example', 'No permission to open the dashboard'),
    ]) {
      await signIn(tester, email);
      expect(find.text(title), findsOneWidget);
      await tester.tap(find.text('Sign out'));
      await settle(tester);
    }
    expect(find.textContaining('Kerala, India'), findsNothing);

    auth.enter(FakeAccount('phone', isAnonymous: true, claims: profile('India', 'Tamil Nadu', 'x')));
    await settle(tester);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget, reason: 'phones sign in anonymously');
    expect(db.asked, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pages follow the permissions, and the dashboard follows the claims', (tester) async {
    kumar.claims = profile('India', 'Tamil Nadu', 'Tamil Nadu Transport Authority', ['dashboard.read']);
    await open(tester);
    await signIn(tester, 'kumar@tn.example');
    expect(find.text('Map'), findsNothing);
    expect(find.text('Analytics'), findsNothing);
    await tester.tap(find.text('Advisories'));
    await settle(tester);
    expect(find.text('Your account can read notices but not publish them.'), findsOneWidget);
    expect(find.text('Publish'), findsNothing);

    kumar.claims = profile('India', 'Tamil Nadu', 'Tamil Nadu Transport Authority', [...reading, 'advisories.write']);
    auth.renew();
    await settle(tester);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('Publish'), findsOneWidget);

    kumar.failure = Exception('offline');
    auth.renew();
    await settle(tester);
    expect(field('Region', 'Tamil Nadu'), findsOneWidget, reason: 'a failed check changes nothing');
    kumar.failure = null;

    kumar.claims = perera.claims;
    auth.renew();
    await settle(tester);
    expect(field('Country', 'Sri Lanka'), findsOneWidget);

    kumar.claims = {};
    auth.renew();
    await settle(tester);
    expect(find.text('No access to this portal'), findsOneWidget);
    expect(db.listening, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  test('signing out forgets the maps', () async {
    RegionLoader.forget(); // the widget tests above ran on their own clock
    final before = await RegionLoader.load(tamilNadu);
    expect(await RegionLoader.load(tamilNadu), same(before));
    RegionLoader.forget();
    expect(await RegionLoader.load(tamilNadu), isNot(same(before)));
  });
}
