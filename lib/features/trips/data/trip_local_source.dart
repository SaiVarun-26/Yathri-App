import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/track_point.dart';
import 'trip_dto.dart';

/// Where trips are kept. Replaced in tests.
@visibleForTesting
Future<Directory> Function() tripsDirectory = getApplicationDocumentsDirectory;

/// On-device persistence for trips. Swap for SQLite/Drift without touching
/// the repository if volume grows.
abstract interface class TripLocalSource {
  Future<List<TripDto>> readAll();
  Future<void> writeAll(List<TripDto> trips);

  /// Removes every trace, including copies of a damaged file.
  Future<void> erase();
}

class FileTripLocalSource implements TripLocalSource {
  static const _name = 'yathri_trips.json';
  File? _file;

  /// Last known contents. Only this class writes the file (the background
  /// service uses [PendingTripInbox]), so it never goes stale.
  List<TripDto>? _cache;

  Future<File> _resolve() async {
    final cached = _file;
    if (cached != null) return cached;
    final dir = await tripsDirectory();
    return _file = File('${dir.path}/$_name');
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

  @override
  Future<void> erase() async {
    await writeAll(const []);
    final dir = await tripsDirectory();
    await for (final entity in dir.list()) {
      if (entity is File && _fileName(entity).startsWith('$_name.')) await entity.delete();
    }
  }
}

String _fileName(File file) => file.path.split(RegExp(r'[/\\]')).last;

/// The trip being recorded, so that it survives Android stopping the service
/// half way. One line of JSON per GPS fix, only ever added to. Each line starts
/// with the line break, so one that was cut off cannot spoil the next.
abstract final class ActiveTripLog {
  static Future<File> _file() async => File('${(await tripsDirectory()).path}/active_trip.jsonl');

  static Future<void> add(List<TrackPoint> fixes) async {
    final file = await _file();
    await file.writeAsString(
      [for (final p in fixes) '\n${jsonEncode(p.toJson())}'].join(),
      mode: FileMode.append,
      flush: true,
    );
  }

  static Future<List<TrackPoint>> read() async {
    final file = await _file();
    if (!await file.exists()) return const [];
    final out = <TrackPoint>[];
    for (final line in (await file.readAsString()).split('\n')) {
      if (line.isEmpty) continue;
      try {
        out.add(TrackPoint.fromJson(jsonDecode(line) as Map));
      } catch (_) {
        continue; // cut off when the service was stopped
      }
    }
    return out;
  }

  static Future<void> clear() async {
    final file = await _file();
    if (await file.exists()) await file.delete();
  }
}

/// A drop-box of trips detected by the background service.
///
/// The service isolate may outlive the UI isolate, so every detected trip is
/// written as its own file here. The UI imports and deletes them.
///
/// Both sides take a trip by renaming its file, which only one of them can do.
/// That is what guarantees a trip is shared once: `.json` is waiting,
/// `.importing` belongs to the app and `.sharing` to the service.
abstract final class PendingTripInbox {
  static const _waiting = '.json';
  static const _importing = '.importing';
  static const _claimed = '.sharing';

  static Future<Directory> _dir() async {
    final base = await tripsDirectory();
    final dir = Directory('${base.path}/pending_trips');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<void> put(TripDto trip) async {
    final dir = await _dir();
    final tmp = File('${dir.path}/${trip.id}.tmp');
    await tmp.writeAsString(jsonEncode(trip.toLocalJson()), flush: true);
    await tmp.rename('${dir.path}/${trip.id}$_waiting');
  }

  /// Takes every waiting trip for the app. Call [done] once they have been
  /// durably saved; until then they are handed out again, so a crash cannot
  /// lose a trip.
  static Future<List<TripDto>> take() async {
    final dir = await _dir();
    final files = [
      await for (final entity in dir.list())
        if (entity is File) entity,
    ];
    final result = <TripDto>[];
    for (final file in files) {
      var mine = file;
      if (file.path.endsWith(_waiting)) {
        try {
          mine = await file.rename(file.path.replaceAll(RegExp(r'\.json$'), _importing));
        } on FileSystemException {
          continue; // the service has just claimed it to share it
        }
      } else if (!file.path.endsWith(_importing)) {
        continue;
      }
      try {
        result.add(TripDto.fromJson(jsonDecode(await mine.readAsString()) as Map));
      } on FileSystemException {
        continue;
      } catch (_) {
        await mine.delete(); // unreadable, discard
      }
    }
    return result;
  }

  static Future<void> done(Iterable<String> ids) async {
    final dir = await _dir();
    for (final id in ids) {
      final file = File('${dir.path}/$id$_importing');
      if (await file.exists()) await file.delete();
    }
  }

  /// Deletes every trip here, whoever has taken it.
  static Future<void> clear() async {
    await (await _dir()).delete(recursive: true);
  }

  /// Trips the app has not collected for at least [age], which means it is
  /// not running. Used by the service to share them itself.
  static Future<List<TripDto>> waitingFor(Duration age) async {
    final dir = await _dir();
    final cutoff = DateTime.now().subtract(age);
    final result = <TripDto>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith(_waiting)) continue;
      try {
        if ((await entity.lastModified()).isAfter(cutoff)) continue;
        result.add(TripDto.fromJson(jsonDecode(await entity.readAsString()) as Map));
      } catch (_) {
        // Being collected right now, or unreadable; the app deals with it.
      }
    }
    return result;
  }

  /// Hides a waiting trip from the app while the service uploads it, so the
  /// two can never both send it. False if the app got there first.
  static Future<bool> claim(String id) async {
    final dir = await _dir();
    try {
      await File('${dir.path}/$id$_waiting').rename('${dir.path}/$id$_claimed');
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// Puts a claimed trip back for the app to collect. The file is updated
  /// before it is handed over, so it can never be shared again by mistake.
  static Future<void> release(TripDto trip) async {
    final dir = await _dir();
    final claimed = File('${dir.path}/${trip.id}$_claimed');
    if (!await claimed.exists()) return; // the user erased their data meanwhile
    final tmp = File('${dir.path}/${trip.id}.tmp');
    await tmp.writeAsString(jsonEncode(trip.toLocalJson()), flush: true);
    await (await tmp.rename(claimed.path)).rename('${dir.path}/${trip.id}$_waiting');
  }

  /// Returns trips left claimed by a service that was killed mid-upload.
  static Future<void> restoreAbandoned() async {
    final dir = await _dir();
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith(_claimed)) continue;
      await entity.rename(entity.path.replaceAll(RegExp(r'\.sharing$'), _waiting));
    }
  }
}
