import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/transparency_log.dart';

class TransparencyRepository {
  static const _key = 'transparency_logs_v1';

  /// Uploads are what people come to check, so they are kept for years. The
  /// notes about trips that stayed on the phone are only a reminder.
  static const _maxUploads = 3000;
  static const _maxNotes = 100;

  Future<List<TransparencyLog>> load() async => _read(await SharedPreferences.getInstance());

  List<TransparencyLog> _read(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      final list = (jsonDecode(raw) as List).map((e) => TransparencyLog.fromJson(e as Map));
      return list.toList()..sort((a, b) => b.time.compareTo(a.time));
    } on FormatException {
      return [];
    }
  }

  Future<List<TransparencyLog>> add(TransparencyLog log) async {
    final prefs = await SharedPreferences.getInstance();
    // Read and written in one go, so two uploads that finish together are
    // both recorded.
    final all = [log, ..._read(prefs)];
    bool upload(TransparencyLog l) => l.kind == TransparencyKind.sharedAnonymous;
    final next = [...all.where(upload).take(_maxUploads), ...all.where((l) => !upload(l)).take(_maxNotes)]
      ..sort((a, b) => b.time.compareTo(a.time));
    await prefs.setString(_key, jsonEncode(next.map((l) => l.toJson()).toList()));
    return next;
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
