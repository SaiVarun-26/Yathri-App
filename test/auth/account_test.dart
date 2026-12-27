import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/auth/data/profile_repository.dart';
import 'package:yathri/features/auth/domain/account.dart';
import 'package:yathri/features/auth/domain/auth_repository.dart';
import 'package:yathri/features/auth/providers/auth_providers.dart';
import 'package:yathri/features/settings/providers/settings_providers.dart';
import 'package:yathri/features/trips/data/trip_dto.dart';
import 'package:yathri/features/trips/data/trip_local_source.dart';
import 'package:yathri/features/trips/data/trip_remote_source.dart';
import 'package:yathri/features/trips/providers/tracking_providers.dart';
import 'package:yathri/features/trips/providers/trip_providers.dart';

import '../fake_account.dart';
import '../fake_database.dart';
import '../fixtures.dart';

/// Who is signed in, and what happens to their trips, from the real providers
/// down to the files and a stand-in database.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late FakeDatabase db;
  late FakeAuthRepository auth;
  late FakeTrackingService phone;

  setUp(() async {
    useRegionFiles();
    dir = await Directory.systemTemp.createTemp('flowatlas_account');
    tripsDirectory = () async => dir;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    SharedPreferences.setMockInitialValues({});
    db = FakeDatabase();
    auth = FakeAuthRepository();
    phone = FakeTrackingService();
  });
  tearDown(() => dir.delete(recursive: true));

  /// Opens the app. Call again for a new launch on the same phone.
  Future<ProviderContainer> launch() async {
    final app = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      profileRepositoryProvider.overrideWithValue(ProfileRepository(db)),
      tripRemoteSourceProvider.overrideWithValue(FirebaseTripRemoteSource(db)),
      trackingServiceProvider.overrideWithValue(phone),
    ]);
    addTearDown(app.dispose);
    app
      ..listen(accountProvider, (_, _) {})
      ..listen(authSessionProvider, (_, _) {})
      ..listen(tripsProvider, (_, _) {})
      ..listen(trackingProvider, (_, _) {});
    await app.read(accountProvider.future);
    await app.read(tripsProvider.future);
    await pumpEventQueue();
    return app;
  }

  Future<bool> never() async => fail('there was nothing to ask about');
  Account? account(ProviderContainer app) => app.read(accountProvider).value?.account;
  Future<SignInOutcome> signIn(ProviderContainer app, Account who, {Future<bool> Function()? mayReplace}) async {
    auth.next = who;
    final outcome = await app.read(accountProvider.notifier).signIn(mayReplace: mayReplace ?? never);
    await pumpEventQueue();
    return outcome;
  }

  Future<void> travel(ProviderContainer app) async {
    await PendingTripInbox.put(TripDto.fromDomain(trip()));
    await app.read(tripsProvider.notifier).importPending();
    await pumpEventQueue();
  }

  Map<String, Object?>? profile(String uid) => (db.read('users/$uid/profile') as Map?)?.cast();
  Map? backup(String uid) => db.read('users/$uid/trips') as Map?;

  test('nobody is signed in on a new phone, and nothing runs', () async {
    final app = await launch();
    expect(account(app), isNull);
    expect((await app.read(authSessionProvider.future)).cloud, isFalse);
    expect(phone.running, isFalse);
    expect(db.writes, isEmpty);
  });

  test('the first sign-in creates a profile with exactly the agreed details', () async {
    final app = await launch();
    expect(await signIn(app, asha), SignInOutcome.signedIn);
    expect(account(app), asha);
    final saved = profile('asha')!;
    expect(saved.keys.toSet().difference({'photoURL'}),
        {'uid', 'displayName', 'email', 'country', 'consent', 'createdAt', 'lastLogin'});
    expect([saved['uid'], saved['displayName'], saved['email'], saved['consent']],
        ['asha', 'Asha Raman', 'asha@example.com', false]);
  });

  test('a later sign-in keeps the joining date and the country', () async {
    db.write('users/asha/profile', {
      'uid': 'asha', 'displayName': 'Asha', 'email': 'old@example.com', 'country': 'LK', 'consent': true,
      'createdAt': 1000, 'lastLogin': 1000, //
    });
    await signIn(await launch(), asha);
    final saved = profile('asha')!;
    expect([saved['createdAt'], saved['country'], saved['email']], [1000, 'LK', 'asha@example.com']);
    expect(saved['lastLogin'], greaterThan(1000));
    expect(saved['consent'], isFalse, reason: 'this phone has not agreed to share');
  });

  test('the next launch restores the session without asking', () async {
    await signIn(await launch(), asha);
    db.writes.clear();
    final again = await launch();
    expect(account(again), asha);
    expect((await again.read(authSessionProvider.future)).cloudUid, 'asha');
    expect(db.writes.where((w) => w.$1.contains('profile')), isEmpty, reason: 'opening the app is not a sign-in');
  });

  test('closing the Google sheet, or being offline, changes nothing', () async {
    final app = await launch();
    auth.next = null;
    expect(await app.read(accountProvider.notifier).signIn(mayReplace: never), SignInOutcome.cancelled);
    auth.failure = SignInFailure.offline;
    await expectLater(app.read(accountProvider.notifier).signIn(mayReplace: never), throwsA(SignInFailure.offline));
    expect(account(app), isNull);
    expect(db.writes, isEmpty);
  });

  group('trips', () {
    test('a guest\'s trips move to the account they sign in with', () async {
      final app = await launch();
      await app.read(accountProvider.notifier).continueAsGuest();
      await pumpEventQueue();
      await travel(app);
      expect(backup('guest-1'), hasLength(1));
      expect(profile('guest-1'), isNull);

      await signIn(app, asha);
      expect(app.read(tripListProvider), hasLength(1));
      expect(backup('asha'), hasLength(1));
      expect((backup('asha')!.values.single as Map).containsKey('route'), isFalse);
    });

    test('come back when the same person signs in again', () async {
      final app = await launch();
      await signIn(app, asha);
      await travel(app);
      await app.read(accountProvider.notifier).signOut();
      expect(account(app), isNull);
      expect(app.read(tripListProvider), hasLength(1), reason: 'they stay on the phone');
      await signIn(app, asha);
      expect(app.read(tripListProvider).single.route, isNotEmpty);
    });

    test('are never given to somebody else', () async {
      final app = await launch();
      await signIn(app, asha);
      await travel(app);
      await app.read(accountProvider.notifier).signOut();

      expect(await signIn(app, ravi, mayReplace: () async => false), SignInOutcome.cancelled);
      expect(account(app), isNull);
      expect(app.read(tripListProvider), hasLength(1));

      expect(await signIn(app, ravi, mayReplace: () async => true), SignInOutcome.signedIn);
      await app.read(tripsProvider.future);
      expect(app.read(tripListProvider), isEmpty);
      expect(await FileTripLocalSource().readAll(), isEmpty);
      expect(backup('ravi'), isNull);
      expect(backup('asha'), hasLength(1), reason: 'her backup is hers');
    });

    test('are restored from the backup on a new phone, without routes', () async {
      db.write('users/asha/trips', {'trip-id-1': TripDto.fromDomain(trip()).toRemoteJson()});
      final app = await launch();
      await signIn(app, asha);
      final restored = app.read(tripListProvider).single;
      expect(restored.id, 'trip-id-1');
      expect(restored.route, isEmpty);
    });
  });

  group('a session that has ended', () {
    test('leads back to signing in, says why, and keeps the trips', () async {
      final app = await launch();
      await signIn(app, asha);
      await travel(app);
      auth.end();
      await pumpEventQueue();
      expect(app.read(accountProvider).value?.ended, SessionEnd.expired);
      expect(app.read(tripListProvider), hasLength(1));
      expect((await app.read(authSessionProvider.future)).cloud, isFalse);
    });

    test('is noticed at launch when the server has closed the account', () async {
      await signIn(await launch(), asha);
      auth.verdict = SessionEnd.closed;
      final app = await launch();
      expect(app.read(accountProvider).value?.ended, SessionEnd.closed);
      expect(auth.current, isNull);
    });

    test('is noticed when Firebase lost it while the app was closed', () async {
      await signIn(await launch(), asha);
      auth.current = null;
      expect((await launch()).read(accountProvider).value?.ended, SessionEnd.expired);
    });

    test('is not mistaken for signing out', () async {
      final app = await launch();
      await signIn(app, asha);
      await app.read(accountProvider.notifier).signOut();
      expect(app.read(accountProvider).value?.ended, isNull);
      expect((await launch()).read(accountProvider).value?.ended, isNull);
    });

    test('is checked at most once an hour', () async {
      await signIn(await launch(), asha);
      final app = await launch();
      final before = auth.checks;
      await app.read(accountProvider.notifier).checkSession();
      expect(auth.checks, before);
    });
  });

  test('detection stops on signing out and carries on after signing in', () async {
    final app = await launch();
    await signIn(app, asha);
    await app.read(trackingProvider.notifier).enable();
    expect(phone.running, isTrue);
    await app.read(accountProvider.notifier).signOut();
    expect(phone.running, isFalse);
    await app.read(trackingProvider.notifier).refreshFromService();
    expect(phone.running, isFalse, reason: 'nobody is signed in');
    await signIn(app, asha);
    await app.read(trackingProvider.notifier).refreshFromService();
    expect(phone.running, isTrue);
  });

  test('a country chosen before the profile could be saved is not lost', () async {
    final app = await launch();
    db.online = false;
    await signIn(app, asha);
    await app.read(accountProvider.notifier).setCountry('LK');
    expect(profile('asha'), isNull);
    db.online = true;
    await pumpEventQueue();
    expect(profile('asha')!['country'], 'LK');
    await app.read(accountProvider.notifier).setCountry('IN');
    expect(profile('asha')!['country'], 'IN');
  });

  test('the profile keeps a copy of the sharing choice', () async {
    final app = await launch();
    app.listen(profileConsentProvider, (_, _) {});
    await signIn(app, asha);
    await app.read(settingsProvider.notifier).setSharing(true);
    await pumpEventQueue();
    expect(profile('asha')!['consent'], isTrue);
  });

  group('deleting the account', () {
    test('removes everything, here and in the cloud', () async {
      final app = await launch();
      await signIn(app, asha);
      await app.read(settingsProvider.notifier).completeOnboarding(share: true);
      await travel(app);
      expect(await app.read(accountProvider.notifier).deleteAccount(), isTrue);
      await pumpEventQueue();
      expect(db.read('users/asha') ?? const {}, isEmpty);
      expect(auth.deleted, ['asha']);
      expect(app.read(tripListProvider), isEmpty);
      expect(await FileTripLocalSource().readAll(), isEmpty);
      final settings = await app.read(settingsProvider.future);
      expect([settings.onboardingDone, settings.shareAnonymously, settings.trackingEnabled], everyElement(isFalse));
      expect(account(app), isNull);
      // The next person is not asked about trips that no longer exist.
      expect(await signIn(app, ravi), SignInOutcome.signedIn);
    });

    test('does nothing unless Google confirms who it is', () async {
      final app = await launch();
      await signIn(app, asha);
      await travel(app);
      auth.next = null;
      expect(await app.read(accountProvider.notifier).deleteAccount(), isFalse);
      auth.failure = SignInFailure.offline;
      await expectLater(app.read(accountProvider.notifier).deleteAccount(), throwsA(SignInFailure.offline));
      expect(account(app), asha);
      expect(backup('asha'), hasLength(1));
      expect(profile('asha'), isNotNull);
    });
  });

  test('initials for any name', () {
    String of(String name, [String email = 'x@example.com']) => Account(uid: 'u', name: name, email: email).initials;
    expect([of('Asha Raman'), of('  ravi '), of('A B C'), of(''), of('தமிழ் செல்வி')], ['AR', 'R', 'AC', 'X', 'தச']);
  });
}
