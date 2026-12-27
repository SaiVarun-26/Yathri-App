import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/app.dart';
import 'package:yathri/core/geo/base_map.dart';
import 'package:yathri/core/theme/app_theme.dart';
import 'package:yathri/features/alerts/domain/local_alert.dart';
import 'package:yathri/features/analytics/providers/analytics_providers.dart';
import 'package:yathri/features/auth/data/profile_repository.dart';
import 'package:yathri/features/auth/domain/auth_repository.dart';
import 'package:yathri/features/auth/providers/auth_providers.dart';
import 'package:yathri/features/diary/presentation/diary_screen.dart';
import 'package:yathri/features/places/providers/places_providers.dart';
import 'package:yathri/features/reports/presentation/report_screen.dart';
import 'package:yathri/features/settings/presentation/settings_screen.dart';
import 'package:yathri/features/trips/domain/transport_mode.dart';
import 'package:yathri/features/trips/domain/trip.dart';
import 'package:yathri/features/trips/presentation/trip_detail_screen.dart';
import 'package:yathri/features/trips/presentation/widgets/trip_row.dart';
import 'package:yathri/features/trips/providers/tracking_providers.dart';
import 'package:yathri/features/trips/providers/trip_providers.dart';

import 'fake_account.dart';
import 'fake_database.dart';
import 'fixtures.dart';

// A Wednesday evening.
final _now = DateTime(2026, 12, 23, 19, 10);

/// Trips there and back on each of the last [days] days.
List<Trip> _history(int days) => [
      for (var back = 0; back < days; back++)
        for (final (hour, out) in [(18, false), (9, true)])
          trip(
            id: 'trip-$back-$hour',
            start: DateTime(_now.year, _now.month, _now.day - back, hour),
            from: out ? guindy : velachery,
            to: out ? velachery : guindy,
          ).copyWith(mode: back.isEven ? TransportMode.bike : TransportMode.walking, modeConfidence: back == 1 ? 0.3 : 0.9),
    ];

class _Trips extends TripsNotifier {
  _Trips(this._list);
  final List<Trip> _list;
  @override
  Future<List<Trip>> build() async => _list;
  @override
  Future<void> importPending() async {}
}

void main() {
  late FakeAuthRepository auth;
  late FakeTrackingService phone;
  late FakeDatabase db;

  setUp(() {
    BaseMap.online = false;
    auth = FakeAuthRepository(next: asha);
    phone = FakeTrackingService();
    db = FakeDatabase();
    SharedPreferences.setMockInitialValues({});
  });

  /// Someone who has already set the app up.
  void known({bool signedIn = true}) {
    SharedPreferences.setMockInitialValues({'onboarding_done': true, 'share_anonymously': true, if (!signedIn) 'guest': true});
    if (signedIn) auth.current = asha;
  }

  Widget app(Widget child, {List<Trip> trips = const [], List<LocalAlert> alerts = const []}) => ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(_now),
          tripsProvider.overrideWith(() => _Trips(trips)),
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(ProfileRepository(db)),
          trackingServiceProvider.overrideWithValue(phone),
          activeAlertsProvider.overrideWithValue(alerts),
          areaLookupProvider.overrideWithValue((_) async => 'Thiruvanmiyur East'),
        ],
        child: child,
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      // The stand-in database answers in real time.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  void screen(WidgetTester tester, Size size, [double scale = 1]) {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('first launch', () {
    testWidgets('welcome, Google, three questions, home', (tester) async {
      screen(tester, const Size(900, 1800));
      await tester.pumpWidget(app(const FlowAtlasApp()));
      await settle(tester);
      expect(phone.running, isFalse);

      await tester.tap(find.text('Continue with Google'));
      await settle(tester);
      expect(find.text('Private by design'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse, reason: 'sharing is off unless chosen');
      await tester.tap(find.byType(Switch));
      await tester.tap(find.text('Sri Lanka'));
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await settle(tester);
      expect(find.text('Your vehicle'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await settle(tester);

      // Google Play's required wording, before Android asks.
      expect(find.textContaining('collects location data'), findsOneWidget);
      expect(find.textContaining('even when the app is closed or not in use'), findsOneWidget);
      expect(phone.running, isFalse);
      await tester.tap(find.text('Allow location'));
      await settle(tester);

      expect(find.textContaining('Asha'), findsOneWidget);
      expect(phone.running, isTrue);
      final profile = db.read('users/asha/profile')! as Map;
      expect([profile['country'], profile['consent']], ['LK', true]);
      await close(tester);
    });

    testWidgets('without an account, and without location', (tester) async {
      screen(tester, const Size(900, 1800));
      await tester.pumpWidget(app(const FlowAtlasApp()));
      await settle(tester);
      await tester.tap(find.text('Use without an account'));
      await settle(tester);
      expect(find.text('Your country'), findsNothing, reason: 'there is no profile to keep it in');
      await tester.tap(find.text('Continue'));
      await settle(tester);
      await tester.tap(find.text('Continue'));
      await settle(tester);
      await tester.tap(find.text('Not now'));
      await settle(tester);
      expect(find.text('Trip detection is off'), findsOneWidget);
      expect(phone.running, isFalse);
      expect(db.writes, isEmpty);
      await close(tester);
    });

    testWidgets('a sign-in that fails says why, and can be tried again', (tester) async {
      screen(tester, const Size(900, 1800));
      auth.failure = SignInFailure.offline;
      await tester.pumpWidget(app(const FlowAtlasApp()));
      await settle(tester);
      await tester.tap(find.text('Continue with Google'));
      await settle(tester);
      expect(find.text(SignInFailure.offline.message), findsOneWidget);
      auth.failure = null;
      await tester.tap(find.text('Continue with Google'));
      await settle(tester);
      expect(find.text('Private by design'), findsOneWidget);
      await close(tester);
    });
  });

  testWidgets('someone who is signed in goes straight home', (tester) async {
    known();
    screen(tester, const Size(900, 1800));
    await tester.pumpWidget(app(const FlowAtlasApp(), trips: _history(3)));
    await settle(tester);
    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('Today'), findsWidgets);
    await close(tester);
  });

  testWidgets('a session that ends returns to the welcome page with a reason', (tester) async {
    known();
    screen(tester, const Size(900, 1800));
    await tester.pumpWidget(app(const FlowAtlasApp()));
    await settle(tester);
    auth.end();
    await settle(tester);
    expect(find.textContaining('Your session has ended'), findsOneWidget);
    await close(tester);
  });

  testWidgets('settings: sign out, and back to the welcome page', (tester) async {
    known();
    screen(tester, const Size(900, 2600));
    await tester.pumpWidget(app(const FlowAtlasApp()));
    await settle(tester);
    await tester.tap(find.byTooltip('Account and settings'));
    await settle(tester);
    expect(find.text('asha@example.com'), findsOneWidget);
    await tester.tap(find.text('Sign out'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await settle(tester);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.textContaining('has ended'), findsNothing);
    await close(tester);
  });

  testWidgets('pages are built when first opened, kept, and paused out of sight', (tester) async {
    known();
    screen(tester, const Size(900, 1800));
    await tester.pumpWidget(app(const FlowAtlasApp(), trips: _history(40)));
    await settle(tester);
    expect(find.byType(DiaryScreen, skipOffstage: false), findsNothing);

    await tester.tap(find.text('Diary'));
    await settle(tester);
    expect(find.byType(DiaryScreen), findsOneWidget);
    expect(find.byType(TripRow, skipOffstage: false).evaluate().length, lessThan(40), reason: 'eighty trips, a few built');
    await tester.enterText(find.byType(TextField), 'walk');
    await settle(tester);
    expect(find.textContaining('40 trips'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await settle(tester);
    expect(find.byType(DiaryScreen), findsNothing);
    final diary = find.byType(DiaryScreen, skipOffstage: false);
    expect(TickerMode.valuesOf(tester.element(diary)).enabled, isFalse);
    await tester.tap(find.text('Diary'));
    await settle(tester);
    expect(find.text('walk'), findsOneWidget, reason: 'left as it was');
    await close(tester);
  });

  testWidgets('the way of travelling can be corrected', (tester) async {
    known();
    screen(tester, const Size(900, 1800));
    await tester.pumpWidget(app(const FlowAtlasApp(), trips: _history(2)));
    await settle(tester);
    await tester.tap(find.byType(TripRow).first);
    await settle(tester);
    await tester.tap(find.text('Tap if this is wrong'));
    await settle(tester);
    expect(find.text('How did you travel?'), findsOneWidget);
    await close(tester);
  });

  // Text in tests is about twice as wide as on a phone, so these are harsher
  // than any real screen.
  group('nothing overflows', () {
    final alert = LocalAlert(
      id: 'a',
      type: AlertType.roadClosure,
      title: 'Anna Salai closed near Gemini flyover until further notice',
      message: 'Metro works until Sunday. Use Cathedral Road instead.',
      issuedAt: _now,
      expiresAt: _now.add(const Duration(days: 1)),
    );
    final sizes = <(Size, double)>[
      (const Size(320, 568), 1),
      (const Size(360, 740), 1.3),
      (const Size(412, 915), 2),
      (const Size(740, 360), 1.3),
      (const Size(1024, 768), 1),
    ];

    Future<void> scroll(WidgetTester tester) async {
      for (var i = 0; i < 14; i++) {
        final list = find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical);
        if (list.evaluate().isEmpty) return;
        await tester.drag(list.last, const Offset(0, -300), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    for (final (size, scale) in sizes) {
      final name = '${size.width.round()}×${size.height.round()} at ${scale}x';

      testWidgets('$name: every tab', (tester) async {
        for (final trips in [_history(12), <Trip>[]]) {
          known(signedIn: trips.isNotEmpty);
          screen(tester, size, scale);
          await tester.pumpWidget(app(const FlowAtlasApp(), trips: trips, alerts: [alert]));
          await settle(tester);
          for (final tab in ['Home', 'Diary', 'Insights', 'Rewards', 'Privacy']) {
            await tester.tap(find.text(tab).last, warnIfMissed: false);
            await settle(tester);
            await scroll(tester);
            expect(tester.takeException(), isNull, reason: tab);
          }
          await close(tester);
        }
      });

      testWidgets('$name: other pages', (tester) async {
        screen(tester, size, scale);
        for (final signedIn in [true, false]) {
          known(signedIn: signedIn);
          for (final page in [const SettingsScreen(), const ReportScreen(), const TripDetailScreen(tripId: 'trip-1-9')]) {
            await tester.pumpWidget(app(MaterialApp(theme: AppTheme.light, home: page), trips: _history(3)));
            await settle(tester);
            await scroll(tester);
            expect(tester.takeException(), isNull, reason: '$page');
            await close(tester);
          }
        }
      });

      testWidgets('$name: the first launch', (tester) async {
        SharedPreferences.setMockInitialValues({'signed_in_uid': 'asha'});
        screen(tester, size, scale);
        await tester.pumpWidget(app(const FlowAtlasApp()));
        await settle(tester);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Continue with Google'));
        await tester.tap(find.text('Continue with Google'));
        await settle(tester);
        for (var step = 0; step < 3; step++) {
          await scroll(tester);
          expect(tester.takeException(), isNull, reason: 'step $step');
          if (step < 2) {
            await tester.tap(find.text('Continue'));
            await settle(tester);
          }
        }
        await close(tester);
      });
    }
  });
}
