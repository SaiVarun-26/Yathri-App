import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yathri/features/auth/domain/account.dart';
import 'package:yathri/features/auth/domain/auth_repository.dart';
import 'package:yathri/features/trips/services/tracking_service.dart';

const asha = Account(uid: 'asha', name: 'Asha Raman', email: 'asha@example.com');
const ravi = Account(uid: 'ravi', name: 'Ravi', email: 'ravi@example.com');

/// Google and Firebase, as the app sees them. [next] is who chooses their
/// account on the next sign-in; null closes the sheet.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.current, this.next});

  @override
  Account? current;
  Account? next;

  /// Thrown by the next sign-in or confirmation, if set.
  Object? failure;

  /// What the server says about the session.
  SessionEnd? verdict;
  int checks = 0;
  final deleted = <String>[];
  final _changes = StreamController<Account?>.broadcast();

  /// The session ends from outside, as when Firebase refuses to renew it.
  void end() {
    current = null;
    _changes.add(null);
  }

  @override
  bool get available => true;

  @override
  Stream<Account?> get changes => _changes.stream;

  void _enter(Account? account) {
    current = account;
    _changes.add(account);
  }

  @override
  Future<Account?> signInWithGoogle() async {
    if (failure case final f?) throw f;
    if (next != null) _enter(next);
    return next;
  }

  @override
  Future<String> guestSession() async => 'guest-1';

  @override
  Future<SessionEnd?> check() async {
    checks++;
    return verdict;
  }

  @override
  Future<void> signOut() async => _enter(null);

  @override
  Future<bool> confirmIdentity() async {
    if (failure case final f?) throw f;
    return next != null;
  }

  @override
  Future<void> deleteAccount() async {
    deleted.add(current!.uid);
    _enter(null);
  }
}

/// A phone where detection can always be turned on.
class FakeTrackingService extends Fake implements TrackingService {
  bool running = false;
  final _messages = StreamController<Map<dynamic, dynamic>>.broadcast();

  @override
  Stream<Map<dynamic, dynamic>> get messages => _messages.stream;
  @override
  Future<bool> get isRunning async => running;
  @override
  Future<TrackingPermissionResult> checkPermission() async => TrackingPermissionResult.granted;
  @override
  Future<TrackingPermissionResult> requestPermissions() async => TrackingPermissionResult.granted;
  @override
  Future<bool> start() async => running = true;
  @override
  Future<void> stop() async => running = false;
  @override
  void requestSnapshot() {}
  @override
  Future<void> discardTrip() async {}
}
