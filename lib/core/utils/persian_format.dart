import 'package:shamsi_date/shamsi_date.dart';

/// Utilities for formatting Persian (Jalali) dates, times, and digits.
abstract final class PersianFormat {
  static const List<String> _persianDigits = <String>[
    '۰',
    '۱',
    '۲',
    '۳',
    '۴',
    '۵',
    '۶',
    '۷',
    '۸',
    '۹',
  ];

  /// Converts ASCII digits (`0-9`) in [input] to Persian digits (`۰-۹`).
  static String digits(Object input) {
    final String raw = input.toString();
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < raw.length; i++) {
      final int code = raw.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        buffer.write(_persianDigits[code - 48]);
      } else {
        buffer.write(raw[i]);
      }
    }
    return buffer.toString();
  }

  /// Formats [dateTime] as a full Persian date: `چهارشنبه ۵ آذر ۱۴۰۵`.
  static String fullJalaliDate(DateTime dateTime) {
    final Jalali j = Jalali.fromDateTime(dateTime.toLocal());
    final JalaliFormatter f = j.formatter;
    return digits('${f.wN} ${j.day} ${f.mN} ${j.year}');
  }

  /// Formats [dateTime] as `YYYY/MM/DD` in Jalali with Persian digits.
  static String shortJalaliDate(DateTime dateTime) {
    final Jalali j = Jalali.fromDateTime(dateTime.toLocal());
    final String m = j.month.toString().padLeft(2, '0');
    final String d = j.day.toString().padLeft(2, '0');
    return digits('${j.year}/$m/$d');
  }

  /// Formats [dateTime] local time as `HH:mm` with Persian digits.
  static String timeHm(DateTime dateTime) {
    final DateTime local = dateTime.toLocal();
    final String hh = local.hour.toString().padLeft(2, '0');
    final String mm = local.minute.toString().padLeft(2, '0');
    return digits('$hh:$mm');
  }
}
