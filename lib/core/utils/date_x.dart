/// Calendar helpers shared by the data and presentation layers.
///
/// Timestamps are always stored as real `DateTime` values (Gregorian) so that
/// calculations are exact. Persian (Jalali) formatting happens exclusively in
/// the presentation layer through `shamsi_date`.
library;

/// Formats [dateTime] as the `YYYY-MM-DD` key stored in
/// `attendance_records.date_only`.
///
/// The string is lexicographically sortable and is used for fast monthly range
/// queries without calling any date function inside SQLite.
String toDateOnly(DateTime dateTime) {
  final DateTime local = dateTime.toLocal();
  final String year = local.year.toString().padLeft(4, '0');
  final String month = local.month.toString().padLeft(2, '0');
  final String day = local.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Midnight (local time) of the day that contains [dateTime].
DateTime startOfDay(DateTime dateTime) {
  final DateTime local = dateTime.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// First instant of the month that contains [dateTime].
DateTime startOfMonth(DateTime dateTime) =>
    DateTime(dateTime.year, dateTime.month);

/// First instant of the month after the one that contains [dateTime].
///
/// Using an **exclusive** upper bound avoids the classic "31st of the month"
/// off-by-one bug and works for any month length.
DateTime startOfNextMonth(DateTime dateTime) =>
    DateTime(dateTime.year, dateTime.month + 1);

/// `true` when both instants fall on the same local calendar day.
bool isSameCalendarDay(DateTime a, DateTime b) =>
    toDateOnly(a) == toDateOnly(b);
