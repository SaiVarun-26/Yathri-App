import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'trip_dto.dart';

/// On-device persistence for trips. Swap for SQLite/Drift without touching
/// the repository if volume grows.
abstract interface class TripLocalSource {
  Future<List<TripDto>> readAll();
  Future<void> writeAll(List<TripDto> trips);
}

class FileTripLocalSource implements TripLocalSource {
  File? _file;

  /// Last known contents. Only this class writes the file (the background
  /// service uses [PendingTripInbox]), so it never goes stale.
  List<TripDto>? _cache;

  Future<File> _resolve() async {
    final cached = _file;
    if (cached != null) return cached;
    final dir = await getApplicationDocumentsDirectory();
    return _file = File('${dir.path}/yathri_trips.json');
  }

  @override
  Future<List<TripDto>> readAll() async {
    final cached = _cache;
    if (cached != null) return [...cached];

    final file = await _resolve();
    if (!await file.exists()) return [];
    try {
      // Years of routes can run to many megabytes; parse off the UI thread.
      final trips = await compute(_decode, await file.readAsString());
      _cache = trips;
      return [...trips];
    } on FormatException {
      // Damaged file: start clean rather than crash, but set the original
      // aside so the next save cannot overwrite what might be recoverable.
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await file.rename('${file.path}.damaged-$stamp');
      return [];
    }
  }

  static List<TripDto> _decode(String raw) {
    final list = jsonDecode(raw);
    if (list is! List) throw const FormatException('Expected a list of trips');
    final out = <TripDto>[];
    for (final e in list) {
      try {
        out.add(TripDto.fromJson(e as Map));
      } catch (_) {
        // One unreadable trip must not hide all the others.
      }
    }
    return out;
  }

  static String _encode(List<TripDto> trips) =>
      jsonEncode([for (final t in trips) t.toLocalJson()]);

  @override
  Future<void> writeAll(List<TripDto> trips) async {
    final file = await _resolve();
    // Write to a temp file then rename, so a crash never leaves a half-written file.
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(await compute(_encode, trips), flush: true);
    await tmp.rename(file.path);
    _cache = [...trips];
  }
}

/// A drop-box of trips detected by the background service.
///
/// The service isolate may outlive the UI isolate, so every detected trip is
/// written as its own file here. The UI imports and deletes them. One file per
/// trip means the two isolates never contend for the same file.
class PendingTripInbox {
  static Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/pending_trips');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<void> put(TripDto trip) async {
    final dir = await _dir();
    final tmp = File('${dir.path}/${trip.id}.tmp');
    await tmp.writeAsString(jsonEncode(trip.toLocalJson()), flush: true);
    await tmp.rename('${dir.path}/${trip.id}.json');
  }

  /// Reads waiting trips without removing them. Call [remove] only after
  /// they have been durably saved, so a crash cannot lose a trip.
  static Future<List<TripDto>> peek() async {
    final dir = await _dir();
    final result = <TripDto>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        result.add(TripDto.fromJson(jsonDecode(await entity.readAsString()) as Map));
      } on FileSystemException {
        continue; // the service has just claimed it to share it
      } catch (_) {
        await entity.delete(); // unreadable, discard
      }
    }
    return result;
  }

  /// Trips the app has not collected for at least [age], which means it is
  /// not running. Used by the service to share them itself.
  static Future<List<TripDto>> waitingFor(Duration age) async {
    final dir = await _dir();
    final cutoff = DateTime.now().subtract(age);
    final result = <TripDto>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        if ((await entity.lastModified()).isAfter(cutoff)) continue;
        result.add(TripDto.fromJson(jsonDecode(await entity.readAsString()) as Map));
      } catch (_) {
        // Being collected right now, or unreadable; the app deals with it.
      }
    }
    return result;
  }

  static const _claimed = '.sharing';

  /// Hides a waiting trip from the app while the service uploads it, so the
  /// two can never both send it. False if the app got there first.
  static Future<bool> claim(String id) async {
    final dir = await _dir();
    try {
      await File('${dir.path}/$id.json').rename('${dir.path}/$id$_claimed');
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// Puts a claimed trip back for the app to collect.
  static Future<void> release(TripDto trip) async {
    await put(trip);
    final dir = await _dir();
    final claimed = File('${dir.path}/${trip.id}$_claimed');
    if (await claimed.exists()) await claimed.delete();
  }

  /// Returns trips left claimed by a service that was killed mid-upload.
  static Future<void> restoreAbandoned() async {
    final dir = await _dir();
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith(_claimed)) continue;
      await entity.rename(entity.path.replaceAll(RegExp(r'\.sharing$'), '.json'));
    }
  }

  static Future<void> remove(Iterable<String> ids) async {
    final dir = await _dir();
    for (final id in ids) {
      final f = File('${dir.path}/$id.json');
      if (await f.exists()) await f.delete();
    }
  }
}
