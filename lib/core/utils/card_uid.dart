import '../constants/app_constants.dart';

/// Canonicalization of NFC card UIDs.
///
/// Platforms report the same card in different shapes (`d4:27:88:ce`,
/// `D4-27-88-CE`, `D42788CE`, sometimes with a trailing newline). Storing the
/// raw value would create duplicate rows for the same physical card and break
/// the `UNIQUE(uid)` guarantee, so **every** UID is normalized before it
/// reaches the database and displayed in a human friendly form afterwards.
abstract final class CardUid {
  static final RegExp _separators = RegExp(r'[\s:\-\.]');
  static final RegExp _hexOnly = RegExp('^[0-9A-F]+\$');

  /// Returns the canonical (upper-case, separator-free) UID, or `null` when
  /// [raw] is not a plausible card identifier.
  static String? normalize(String raw) {
    final String candidate = raw.replaceAll(_separators, '').toUpperCase();
    if (candidate.length < AppConstants.minCardUidLength ||
        candidate.length > AppConstants.maxCardUidLength) {
      return null;
    }
    if (candidate.length.isOdd) return null;
    if (!_hexOnly.hasMatch(candidate)) return null;
    return candidate;
  }

  /// Formats a canonical UID for display: `D42788CE` -> `D4:27:88:CE`.
  static String format(String canonicalUid) {
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < canonicalUid.length; i += 2) {
      if (i > 0) buffer.write(':');
      final int end = i + 2 <= canonicalUid.length
          ? i + 2
          : canonicalUid.length;
      buffer.write(canonicalUid.substring(i, end));
    }
    return buffer.toString();
  }

  /// `true` when [raw] is a valid, normalizable card UID.
  static bool isValid(String raw) => normalize(raw) != null;
}
