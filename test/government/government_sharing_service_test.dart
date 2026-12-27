import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/government/data/gov_trip_uploader.dart';
import 'package:yathri/features/government/domain/anonymous_trip_summary.dart';
import 'package:yathri/features/government/domain/region_config.dart';
import 'package:yathri/features/government/services/government_sharing_service.dart';
import 'package:yathri/features/transparency/data/transparency_repository.dart';
import 'package:yathri/features/transparency/domain/transparency_log.dart';
import 'package:yathri/features/trips/domain/zone.dart';

import '../fixtures.dart';

class _Uploader implements GovTripUploader {
  _Uploader({this.offline = false});
  final bool offline;
  final sent = <(String, AnonymousTripSummary)>[];

  @override
  Future<void> upload(RegionConfig region, AnonymousTripSummary summary) async {
    if (offline) throw Exception('offline');
    sent.add((region.name, summary));
  }
}

void main() {
  setUpAll(useRegionFiles);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  GovernmentSharingService service(_Uploader uploader) =>
      GovernmentSharingService(transparency: TransparencyRepository(), uploader: uploader);

  Iterable<TransparencyLog> shared(List<TransparencyLog> logs) =>
      logs.where((l) => l.kind == TransparencyKind.sharedAnonymous);

  test('sends nothing without consent', () async {
    final up = _Uploader();
    final r = await service(up).process(trip(), consented: false);
    expect(up.sent, isEmpty);
    expect(r.trip.sharedWithGovernment, isFalse);
    expect(shared(r.logs), isEmpty);
  });

  test('sends one summary and records exactly what it held', () async {
    final up = _Uploader();
    final r = await service(up).process(trip(), consented: true);
    expect(up.sent, hasLength(1));
    expect(r.trip.sharedWithGovernment, isTrue);
    final log = shared(r.logs).single;
    expect(log.fields, ['Origin zone', 'Destination zone', 'Mode', 'Distance', 'Duration', 'Date and hour']);
    expect(log.detail, contains('8.5 km in about 20 min, 27 Dec around 9 AM'));
    expect(log.detail, contains('Sent to: Tamil Nadu.'));
  });

  test('sends each trip to the one government it belongs to', () async {
    Future<List<String>> sentFor(Zone from, Zone to) async {
      final up = _Uploader();
      final r = await service(up).process(trip(from: from, to: to), consented: true);
      expect(r.trip.sharedWithGovernment, up.sent.isNotEmpty);
      return [for (final (region, _) in up.sent) region];
    }

    expect(await sentFor(guindy, velachery), ['Tamil Nadu']);
    expect(await sentFor(colombo, kandy), ['Sri Lanka']);
    expect(await sentFor(guindy, colombo), ['Tamil Nadu'], reason: 'the one it started in');
    expect(await sentFor(bengaluru, salem), ['Tamil Nadu'], reason: 'the one it ended in');
    expect(await sentFor(bengaluru, bengaluru), isEmpty, reason: 'no government here receives trips');
  });

  test('leaves the trip unshared when the upload fails, so it is retried', () async {
    final r = await service(_Uploader(offline: true)).process(trip(), consented: true);
    expect(r.trip.sharedWithGovernment, isFalse);
    expect(shared(r.logs), isEmpty);
  });

  test('logs a trip shared from the background without sending it again', () async {
    final up = _Uploader();
    final r = await service(up).process(trip(shared: true), consented: true);
    expect(up.sent, isEmpty);
    expect(shared(r.logs), hasLength(1));
  });
}
