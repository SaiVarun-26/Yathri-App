import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yathri/features/transparency/data/transparency_repository.dart';
import 'package:yathri/features/transparency/domain/transparency_log.dart';

void main() {
  test('notes about trips kept on the phone never push out an upload', () async {
    SharedPreferences.setMockInitialValues({});
    final log = TransparencyRepository();
    TransparencyLog entry(int i, TransparencyKind kind) =>
        TransparencyLog(id: '$i-$kind', time: DateTime(2026, 1, 1, 0, i), kind: kind, title: '', detail: '');

    for (var i = 0; i < 160; i++) {
      await log.add(entry(i, TransparencyKind.keptOnDevice));
      await log.add(entry(i, TransparencyKind.sharedAnonymous));
    }
    final all = await log.load();
    expect(all.where((l) => l.kind == TransparencyKind.sharedAnonymous), hasLength(160));
    expect(all.where((l) => l.kind == TransparencyKind.keptOnDevice), hasLength(100));
    expect(all.first.time, DateTime(2026, 1, 1, 0, 159));
  });

  test('two uploads that finish together are both recorded', () async {
    SharedPreferences.setMockInitialValues({});
    final log = TransparencyRepository();
    await Future.wait([
      for (final id in ['a', 'b'])
        log.add(TransparencyLog(
            id: id, time: DateTime(2026), kind: TransparencyKind.sharedAnonymous, title: '', detail: '')),
    ]);
    expect(await log.load(), hasLength(2));
  });
}
