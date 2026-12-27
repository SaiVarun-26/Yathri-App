/// Wall-clock time in one place, whatever time zone the viewer's computer or
/// the traveller's phone is set to.
///
/// "8 am" on the Government portal must mean 8 am where the trip happened.
/// Values are ordinary [DateTime]s whose fields (day, hour, weekday) read as
/// local time there. Compare them only with each other.
class LocalClock {
  const LocalClock(this.utcOffset, this.name);

  final Duration utcOffset;

  /// "Indian time", for sentences.
  final String name;

  DateTime fromEpoch(int milliseconds) {
    final u = DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true).add(utcOffset);
    return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second);
  }

  int toEpoch(DateTime wallClock) => DateTime.utc(
        wallClock.year,
        wallClock.month,
        wallClock.day,
        wallClock.hour,
        wallClock.minute,
        wallClock.second,
      ).subtract(utcOffset).millisecondsSinceEpoch;

  DateTime now() => fromEpoch(DateTime.now().millisecondsSinceEpoch);
}
