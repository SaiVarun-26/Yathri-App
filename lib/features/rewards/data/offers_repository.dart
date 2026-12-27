import 'package:firebase_database/firebase_database.dart';

import '../domain/rewards.dart';

/// Reads partner offers from `offers/{id}`: `title`, `partner` and `level`.
/// Entries are added by the project owner in the Firebase console.
class OffersRepository {
  OffersRepository(this._db);
  final FirebaseDatabase _db;

  Stream<List<PartnerOffer>> watch() => _db.ref('offers').onValue.map((event) {
        final raw = event.snapshot.value;
        if (raw is! Map) return const <PartnerOffer>[];
        final offers = <PartnerOffer>[];
        for (final v in raw.values) {
          if (v is! Map) continue;
          final title = v['title'];
          final partner = v['partner'];
          final level = v['level'];
          if (title is String && partner is String && level is num) {
            offers.add(PartnerOffer(title, partner, level.toInt()));
          }
        }
        return offers..sort((a, b) => a.requiredLevel.compareTo(b.requiredLevel));
      });
}
