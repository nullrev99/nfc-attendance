import 'day_key.dart';

/// Days of the Persian week, in the order the UI shows them (Saturday first).
///
/// This is the **only** place in the app that converts between Dart's
/// `DateTime.weekday` (Monday = 1 … Sunday = 7) and the Persian week.
/// Nothing else may do `+1` / `% 7` weekday arithmetic.
enum PersianWeekday {
  saturday('شنبه'),
  sunday('یکشنبه'),
  monday('دوشنبه'),
  tuesday('سه‌شنبه'),
  wednesday('چهارشنبه'),
  thursday('پنجشنبه'),
  friday('جمعه');

  const PersianWeekday(this.label);

  /// Persian display name.
  final String label;

  /// Bit used in [WeekdaySet.mask]. Saturday = bit 0 … Friday = bit 6.
  int get bit => 1 << index;

  /// Maps Dart's `DateTime.weekday` (Monday = 1 … Sunday = 7).
  static PersianWeekday fromDartWeekday(int dartWeekday) {
    if (dartWeekday < DateTime.monday || dartWeekday > DateTime.sunday) {
      throw RangeError.range(dartWeekday, 1, 7, 'dartWeekday');
    }
    // Saturday (6) → 0, Sunday (7) → 1, Monday (1) → 2, … Friday (5) → 6.
    return PersianWeekday.values[(dartWeekday + 1) % 7];
  }

  static PersianWeekday of(DayKey day) => fromDartWeekday(day.dartWeekday);
}

/// An immutable set of class weekdays, stored as a locale-independent 7-bit
/// mask (Saturday = bit 0 … Friday = bit 6).
final class WeekdaySet {
  const WeekdaySet._(this.mask);

  factory WeekdaySet.fromMask(int mask) {
    if (mask < 0 || mask > 0x7F) {
      throw RangeError.range(mask, 0, 0x7F, 'mask');
    }
    return WeekdaySet._(mask);
  }

  factory WeekdaySet.of(Iterable<PersianWeekday> days) {
    int mask = 0;
    for (final PersianWeekday d in days) {
      mask |= d.bit;
    }
    return WeekdaySet._(mask);
  }

  static const WeekdaySet empty = WeekdaySet._(0);

  final int mask;

  bool contains(PersianWeekday day) => mask & day.bit != 0;

  bool get isEmpty => mask == 0;

  /// Members in Persian week order (Saturday first).
  List<PersianWeekday> get days =>
      PersianWeekday.values.where(contains).toList(growable: false);

  @override
  bool operator ==(Object other) => other is WeekdaySet && other.mask == mask;

  @override
  int get hashCode => mask.hashCode;

  @override
  String toString() => 'WeekdaySet(${days.map((d) => d.name).join(',')})';
}
