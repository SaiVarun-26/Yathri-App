import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_test/flutter_test.dart';

/// A small in-memory Realtime Database: enough of the real one's behaviour to
/// run the app's own repositories against it, from phone to portal.
class FakeDatabase extends Fake implements FirebaseDatabase {
  final Map<String, Object?> root = {};
  final _changes = StreamController<void>.broadcast();

  /// Every write that reached the "server", for checking what was sent.
  final writes = <(String, Object?)>[];

  /// Every path anyone has asked for.
  final asked = <String>{};

  /// Paths being listened to at this moment.
  final listening = <String>[];

  bool _online = true;
  bool get online => _online;
  set online(bool value) {
    _online = value;
    _changes.add(null);
  }

  int _pushed = 0;

  @override
  DatabaseReference ref([String? path]) {
    asked.add(path ?? '');
    return _Ref(this, path ?? '');
  }

  Object? read(String path) {
    if (path == '.info/connected') return online;
    Object? node = root;
    for (final part in path.split('/').where((p) => p.isNotEmpty)) {
      if (node is! Map) return null;
      node = node[part];
    }
    return node;
  }

  void write(String path, Object? value) {
    writes.add((path, value));
    final parts = path.split('/');
    Map<String, Object?> node = root;
    for (final p in parts.take(parts.length - 1)) {
      node = (node[p] ??= <String, Object?>{}) as Map<String, Object?>;
    }
    if (value == null) {
      node.remove(parts.last);
    } else {
      node[parts.last] = _resolve(value, node[parts.last]);
    }
    _changes.add(null);
  }

  static Object? _resolve(Object? value, Object? old) => switch (value) {
        {'.sv': 'timestamp'} => DateTime.now().millisecondsSinceEpoch,
        {'.sv': {'increment': final num by}} => (old is num ? old : 0) + by,
        final Map m => <String, Object?>{for (final e in m.entries) '${e.key}': _resolve(e.value, null)},
        _ => value,
      };
}

class _Query extends Fake implements Query {
  _Query(this.db, this._path, {this.orderBy, this.from, this.before, this.last});
  final FakeDatabase db;
  final String _path;
  final String? orderBy;
  final Object? from;
  final Object? before;
  final int? last;

  _Query _with({String? orderBy, Object? from, Object? before, int? last}) => _Query(db, _path,
      orderBy: orderBy ?? this.orderBy, from: from ?? this.from, before: before ?? this.before, last: last ?? this.last);

  @override
  Query orderByChild(String path) => _with(orderBy: path);
  @override
  Query orderByKey() => this;
  @override
  Query startAt(Object? value, {String? key}) => _with(from: value);
  @override
  Query endBefore(Object? value, {String? key}) => _with(before: value);
  @override
  Query limitToLast(int limit) => _with(last: limit);

  Object? _value() {
    final raw = db.read(_path);
    final field = orderBy;
    if (raw is! Map || (field == null && last == null)) return raw;
    num order(Object? v) => v is Map && v[field] is num ? v[field] as num : -1;
    var list = raw.entries.toList();
    if (field == null) {
      list.sort((a, b) => '${a.key}'.compareTo('${b.key}'));
    } else {
      list = [
        for (final e in list)
          if ((from == null || order(e.value) >= (from! as num)) &&
              (before == null || order(e.value) < (before! as num)))
            e,
      ]..sort((a, b) => order(a.value).compareTo(order(b.value)));
    }
    final limit = last;
    if (limit != null && list.length > limit) list = list.sublist(list.length - limit);
    return list.isEmpty ? null : Map<Object?, Object?>.fromEntries(list);
  }

  @override
  Future<DataSnapshot> get() async => _Snapshot(_value());

  @override
  Stream<DatabaseEvent> get onValue {
    late final StreamController<DatabaseEvent> out;
    StreamSubscription<void>? changes;
    out = StreamController(
      onListen: () {
        db.listening.add(_path);
        out.add(_Event(_value()));
        changes = db._changes.stream.listen((_) => out.add(_Event(_value())));
      },
      onCancel: () {
        db.listening.remove(_path);
        return changes?.cancel();
      },
    );
    return out.stream;
  }
}

class _Ref extends _Query implements DatabaseReference {
  _Ref(super.db, super.path);

  @override
  DatabaseReference child(String path) => _Ref(db, '$_path/$path');

  @override
  DatabaseReference push() => _Ref(db, '$_path/-push${db._pushed++}');

  @override
  Future<void> set(Object? value) async => db.write(_path, value);

  @override
  Future<void> update(Map<String, Object?> value) async {
    for (final MapEntry(:key, :value) in value.entries) {
      db.write('$_path/$key', value);
    }
  }

  @override
  Future<void> remove() async => db.write(_path, null);
}

class _Event extends Fake implements DatabaseEvent {
  _Event(this._value);
  final Object? _value;
  @override
  DataSnapshot get snapshot => _Snapshot(_value);
}

class _Snapshot extends Fake implements DataSnapshot {
  _Snapshot(this.value);
  @override
  final Object? value;
}
