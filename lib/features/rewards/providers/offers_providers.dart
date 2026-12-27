import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../data/offers_repository.dart';
import '../domain/rewards.dart';

/// Offers from real partners. Empty until one is published, or when offline
/// on first launch. Listened to only while the Rewards page is in use.
final partnerOffersProvider = StreamProvider.autoDispose<List<PartnerOffer>>((ref) {
  // The database only answers signed-in users.
  final session = ref.watch(authSessionProvider).value;
  if (session == null || !session.cloud) return Stream.value(const <PartnerOffer>[]);
  return OffersRepository(FirebaseDatabase.instance).watch();
});
