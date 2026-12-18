/// Alphabetical order for Persian names.
///
/// SQLite's BINARY collation sorts by code point, which puts «پ», «چ», «ژ»
/// and «گ» after «ی». This comparator follows the Persian alphabet, treats
/// Arabic «ي»/«ك» as «ی»/«ک», folds «أ»/«إ» into «ا», ignores the
/// zero-width non-joiner and tatweel, and compares Persian and ASCII digits
/// as the same digit.
abstract final class PersianCollation {
  static const String _alphabet = 'آابپتثجچحخدذرزژسشصضطظعغفقکگلمنوهی';

  static final Map<int, int> _rank = <int, int>{
    for (int i = 0; i < _alphabet.length; i++) _alphabet.codeUnitAt(i): i,
  };

  static const Map<int, int> _fold = <int, int>{
    0x064A: 0x06CC, // ي → ی
    0x0649: 0x06CC, // ى → ی
    0x0643: 0x06A9, // ك → ک
    0x0623: 0x0627, // أ → ا
    0x0625: 0x0627, // إ → ا
    0x0629: 0x0647, // ة → ه
    0x06C0: 0x0647, // ۀ → ه
    0x0624: 0x0648, // ؤ → و
  };

  /// Collation key: one weight per significant character.
  static List<int> key(String input) {
    final List<int> out = <int>[];
    for (final int raw in input.trim().runes) {
      if (raw == 0x200C || raw == 0x0640 || (raw >= 0x064B && raw <= 0x065F)) {
        continue; // ZWNJ, tatweel, harakat
      }
      int c = _fold[raw] ?? raw;
      if (c >= 0x06F0 && c <= 0x06F9) c = c - 0x06F0 + 0x30; // ۰-۹
      if (c >= 0x0660 && c <= 0x0669) c = c - 0x0660 + 0x30; // ٠-٩
      if (c == 0x20 || c == 0x09) {
        if (out.isNotEmpty && out.last == 0) continue;
        out.add(0); // a word break sorts before any letter
        continue;
      }
      final int? r = _rank[c];
      // Digits and Latin first, then Persian letters, then anything else.
      out.add(r != null ? 0x10000 + r : (c < 0x80 ? 1 + c : 0x20000 + c));
    }
    return out;
  }

  static int compare(String a, String b) {
    final List<int> ka = key(a);
    final List<int> kb = key(b);
    final int n = ka.length < kb.length ? ka.length : kb.length;
    for (int i = 0; i < n; i++) {
      final int d = ka[i] - kb[i];
      if (d != 0) return d;
    }
    return ka.length - kb.length;
  }

  /// Normalized form for search: Arabic «ي»/«ك» become Persian «ی»/«ک»,
  /// «آ»/«أ»/«إ» become «ا», «ئ» becomes «ی», diacritics/ZWNJ/tatweel are
  /// dropped, Persian and Arabic digits become ASCII digits, Latin letters
  /// are lower-cased and runs of whitespace collapse to one space.
  static String normalize(String input) {
    final StringBuffer out = StringBuffer();
    bool lastSpace = true;
    for (final int raw in input.trim().runes) {
      if (raw == 0x200C ||
          raw == 0x200D ||
          raw == 0x0640 ||
          (raw >= 0x064B && raw <= 0x065F)) {
        continue;
      }
      int c = _fold[raw] ?? raw;
      if (c == 0x0622 || c == 0x0627) c = 0x0627; // آ / ا → ا
      if (c == 0x0626) c = 0x06CC; // ئ → ی
      if (c >= 0x06F0 && c <= 0x06F9) c = c - 0x06F0 + 0x30;
      if (c >= 0x0660 && c <= 0x0669) c = c - 0x0660 + 0x30;
      if (c >= 0x41 && c <= 0x5A) c += 0x20;
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
        if (!lastSpace) {
          out.writeCharCode(0x20);
          lastSpace = true;
        }
        continue;
      }
      out.writeCharCode(c);
      lastSpace = false;
    }
    final String result = out.toString();
    return result.endsWith(' ')
        ? result.substring(0, result.length - 1)
        : result;
  }

  /// Whether [haystack] contains [needle] after normalizing both.
  static bool contains(String haystack, String needle) {
    final String n = normalize(needle);
    if (n.isEmpty) return true;
    return normalize(haystack).contains(n);
  }
}
