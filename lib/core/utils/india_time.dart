/// Clock used for everything the Government portal shows.
///
/// Trips happen in India, so an hour such as "8 am" must mean 8 am in India
/// whatever time zone the viewer's computer is set to. Values are ordinary
/// [DateTime]s whose fields (day, hour, weekday) read as Indian wall-clock
/// time. Compare them only with each other.
abstract final class IndiaTime {
  static const _offset = Duration(hours: 5, minutes: 30);

  static DateTime fromEpoch(int milliseconds) {
    final u = DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true).add(_offset);
    return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second);
  }

  static int toEpoch(DateTime wallClock) => DateTime.utc(
        wallClock.year,
        wallClock.month,
        wallClock.day,
        wallClock.hour,
        wallClock.minute,
        wallClock.second,
      ).subtract(_offset).millisecondsSinceEpoch;

  static DateTime now() => fromEpoch(DateTime.now().millisecondsSinceEpoch);
}
