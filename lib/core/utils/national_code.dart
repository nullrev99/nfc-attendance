/// Iranian national code (کد ملی) helpers.
///
/// The code is sensitive personal data. Keep it out of logs, audit
/// snapshots, error messages and analytics. Show it masked except on the
/// member edit screen. See docs/SECURITY_NOTES.md.
abstract final class NationalCode {
  static const String _persian = '۰۱۲۳۴۵۶۷۸۹';
  static const String _arabic = '٠١٢٣٤٥٦٧٨٩';

  /// Converts Persian/Arabic digits to ASCII and drops spaces and dashes.
  /// Returns `null` for empty input.
  static String? normalize(String? input) {
    if (input == null) return null;
    final StringBuffer out = StringBuffer();
    for (final int rune in input.runes) {
      final String ch = String.fromCharCode(rune);
      final int p = _persian.indexOf(ch);
      final int a = _arabic.indexOf(ch);
      if (p >= 0) {
        out.write(p);
      } else if (a >= 0) {
        out.write(a);
      } else if (ch == ' ' || ch == '-' || ch == '\u200c') {
        continue;
      } else {
        out.write(ch);
      }
    }
    final String s = out.toString();
    return s.isEmpty ? null : s;
  }

  /// Whether [code] (already normalized) is a valid 10-digit national code
  /// with a correct check digit.
  static bool isValid(String code) {
    if (!RegExp(r'^\d{10}$').hasMatch(code)) return false;
    if (RegExp(r'^(\d)\1{9}$').hasMatch(code)) return false;
    int sum = 0;
    for (int i = 0; i < 9; i++) {
      sum += int.parse(code[i]) * (10 - i);
    }
    final int r = sum % 11;
    final int check = int.parse(code[9]);
    return r < 2 ? check == r : check == 11 - r;
  }

  /// `******1234`-style mask for lists and confirmations.
  static String mask(String code) => code.length <= 4
      ? code
      : '${'*' * (code.length - 4)}${code.substring(code.length - 4)}';
}
