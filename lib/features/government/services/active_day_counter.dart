import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/active_phones.dart';

/// Makes sure this phone is counted at most once for each day it shares trips.
///
/// Which days were counted is remembered on the phone only.
class ActiveDayCounter {
  ActiveDayCounter(this._phones);
  final ActivePhones _phones;

  static const _counted = 'active_days_counted';
  static const _unlogged = 'active_days_unlogged';
  static const _remember = 60;

  /// Adds this phone to the total for [day], once. Never throws: the count is
  /// a nicety and must not stop a trip from being shared.
  Future<void> record(DateTime day) async {
    final id = _id(day);
    try {
      final prefs = await SharedPreferences.getInstance();
      // The background service keeps its own copy of the preferences.
      await prefs.reload();
      final counted = prefs.getStringList(_counted) ?? const [];
      if (counted.contains(id)) return;
      final next = [...counted, id];
      await prefs.setStringList(_counted, next.length > _remember ? next.sublist(next.length - _remember) : next);
      try {
        await _phones.addOne(day);
      } catch (_) {
        await prefs.setStringList(_counted, counted);
        rethrow;
      }
      await prefs.setStringList(_unlogged, [...?prefs.getStringList(_unlogged), id]);
    } catch (e) {
      debugPrint('Could not add to the daily count: $e');
    }
  }

  /// Days counted since the last call, for the transparency log.
  static Future<List<DateTime>> takeUnlogged() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final days = prefs.getStringList(_unlogged) ?? const [];
    if (days.isNotEmpty) await prefs.remove(_unlogged);
    return [for (final d in days) ?DateTime.tryParse(d)];
  }

  /// Forgets which days were counted. Part of "Delete my data".
  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_counted);
    await prefs.remove(_unlogged);
  }

  static String _id(DateTime day) => DateTime(day.year, day.month, day.day).toIso8601String().substring(0, 10);
}
