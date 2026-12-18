import 'package:shamsi_date/shamsi_date.dart';

/// A local calendar day, stored as the `YYYY-MM-DD` Gregorian key used by
/// `attendance_records.date_only`.
///
/// This is the only day type the attendance rules use. It has no time and no
/// timezone, so a day can never drift across a UTC boundary. Jalali values
/// are produced only at presentation/report boundaries.
final class DayKey implements Comparable<DayKey> {
  DayKey(int year, int month, int day) : this._(DateTime.utc(year, month, day));

  DayKey._(DateTime utcMidnight)
    : _utc = utcMidnight,
      assert(utcMidnight.isUtc);

  /// The local calendar day that contains [instant].
  factory DayKey.fromDateTime(DateTime instant) {
    final DateTime local = instant.isUtc ? instant.toLocal() : instant;
    return DayKey(local.year, local.month, local.day);
  }

  factory DayKey.fromJalali(int year, int month, int day) {
    final Gregorian g = Jalali(year, month, day).toGregorian();
    return DayKey(g.year, g.month, g.day);
  }

  /// Parses a strict `YYYY-MM-DD` key. Returns `null` for anything else,
  /// including impossible dates such as `2025-02-30`.
  static DayKey? tryParse(String key) {
    final RegExpMatch? m = _pattern.firstMatch(key);
    if (m == null) return null;
    final int y = int.parse(m.group(1)!);
    final int mo = int.parse(m.group(2)!);
    final int d = int.parse(m.group(3)!);
    final DayKey parsed = DayKey(y, mo, d);
    if (parsed.year != y || parsed.month != mo || parsed.day != d) return null;
    return parsed;
  }

  static DayKey parse(String key) {
    final DayKey? parsed = tryParse(key);
    if (parsed == null) {
      throw FormatException('Invalid day key', key);
    }
    return parsed;
  }

  static final RegExp _pattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  // Arithmetic is done on a UTC midnight so DST never shifts the day.
  final DateTime _utc;

  int get year => _utc.year;
  int get month => _utc.month;
  int get day => _utc.day;

  /// Dart weekday of this day: Monday = 1 … Sunday = 7.
  int get dartWeekday => _utc.weekday;

  DayKey addDays(int days) => DayKey._(_utc.add(Duration(days: days)));

  /// Whole days from this day to [other] (positive if [other] is later).
  int daysUntil(DayKey other) => other._utc.difference(_utc).inDays;

  Jalali toJalali() => Jalali.fromGregorian(Gregorian(year, month, day));

  /// Local midnight of this day.
  DateTime toLocalDateTime() => DateTime(year, month, day);

  /// `YYYY-MM-DD`, identical to `toDateOnly` in `core/utils/date_x.dart`.
  String get key =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  bool isBefore(DayKey other) => compareTo(other) < 0;
  bool isAfter(DayKey other) => compareTo(other) > 0;

  @override
  int compareTo(DayKey other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) => other is DayKey && other._utc == _utc;

  @override
  int get hashCode => _utc.hashCode;

  @override
  String toString() => key;
}

/// An inclusive range of days.
final class DayRange {
  DayRange(this.first, this.last)
    : assert(!last.isBefore(first), 'last must not be before first');

  /// Every day of the Jalali month [jalaliYear]/[jalaliMonth].
  factory DayRange.jalaliMonth(int jalaliYear, int jalaliMonth) {
    final Jalali start = Jalali(jalaliYear, jalaliMonth, 1);
    return DayRange(
      DayKey.fromJalali(jalaliYear, jalaliMonth, 1),
      DayKey.fromJalali(jalaliYear, jalaliMonth, start.monthLength),
    );
  }

  final DayKey first;
  final DayKey last;

  int get length => first.daysUntil(last) + 1;

  bool contains(DayKey day) => !day.isBefore(first) && !day.isAfter(last);

  Iterable<DayKey> get days sync* {
    for (DayKey d = first; !d.isAfter(last); d = d.addDays(1)) {
      yield d;
    }
  }
}
