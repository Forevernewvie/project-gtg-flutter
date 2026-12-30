/// Date helpers used across features.
///
/// Keep these as pure functions so they're easy to test.
DateTime startOfDay(DateTime dateTime) {
  return DateTime(dateTime.year, dateTime.month, dateTime.day);
}

bool isSameDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

DateTime addCalendarDays(DateTime dateTime, int days) {
  return DateTime(dateTime.year, dateTime.month, dateTime.day + days);
}

int calendarDaysBetween(DateTime from, DateTime to) {
  final start = DateTime.utc(from.year, from.month, from.day);
  final end = DateTime.utc(to.year, to.month, to.day);
  return end.difference(start).inDays;
}

DateTime startOfWeek(DateTime dateTime) {
  final dayStart = startOfDay(dateTime);
  // DateTime.weekday: Mon=1 ... Sun=7
  final daysFromMonday = dayStart.weekday - DateTime.monday;
  return addCalendarDays(dayStart, -daysFromMonday);
}

DateTime startOfMonth(DateTime dateTime) {
  return DateTime(dateTime.year, dateTime.month, 1);
}

bool isInRange(
  DateTime dateTime,
  DateTime startInclusive,
  DateTime endExclusive,
) {
  return !dateTime.isBefore(startInclusive) && dateTime.isBefore(endExclusive);
}
