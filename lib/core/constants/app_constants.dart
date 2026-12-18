/// Application-wide, compile-time constants.
///
/// Anything that is a *business* default (e.g. the monthly session count)
/// lives in the database settings table instead of here, so it can be edited
/// by the administrator at runtime.
abstract final class AppConstants {
  /// Display name of the application (Persian UI).
  static const String appName = 'سامانه حضور و غیاب';

  /// Name of the owning organization. Used as the default value of the
  /// editable `organization_name` setting.
  static const String organizationName = 'سازمان من';

  /// File name of the on-device SQLite database.
  ///
  /// The file is created inside the application documents directory, which is
  /// included in Android/iOS device backups and survives application updates.
  static const String databaseFileName = 'nfc_attendance.sqlite';

  /// Prefix of the monthly Excel export (`Attendance_Report_<profile>_1404_07.xlsx`).
  static const String excelFilePrefix = 'Attendance';

  /// Maximum length of [Users.fullName] (enforced by the database).
  static const int maxFullNameLength = 100;

  /// Maximum length of a profile display name (enforced by the database).
  static const int maxProfileNameLength = 100;

  /// Maximum length of the free-form age group or staff category.
  static const int maxAgeGroupLength = 50;

  /// Minimum length (in hex characters) of a normalized NFC card UID.
  static const int minCardUidLength = 4;

  /// Maximum length (in hex characters) of a normalized NFC card UID.
  static const int maxCardUidLength = 64;

  /// Debounce applied to the live search field on the users list.
  static const Duration searchDebounce = Duration(milliseconds: 300);

  /// Digital Product Identifier used by `share_plus` on iOS/iPadOS.
  static const String sharePositionOriginFallbackKey = 'share_origin';

  /// Name of the developer, shown on the login screen and in Settings > About.
  static const String developerName = 'ماهان سلیمانی';

  /// Developer's Eitaa messenger ID, shown next to [developerName].
  static const String developerEitaaId = '@SnakeOfPython';

  /// Same ID with a leading left-to-right mark so it renders as
  /// `@SnakeOfPython` (not `SnakeOfPython@`) inside right-to-left Persian text.
  static const String developerEitaaLtr = '\u200E@SnakeOfPython';

  /// Human readable app version shown in the UI (keep in sync with pubspec).
  static const String appVersion = '1.0.0';
}
