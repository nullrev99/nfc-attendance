import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/card_uid.dart';
import '../../attendance/domain/rules/day_key.dart';
import 'backup_payload.dart';

/// Validates a backup before it is restored.
///
/// Accepts every format in [BackupFormat.supportedSchemaByVersion] whose
/// schema is not newer than the app's [schemaVersion]. When [rawTables] (the
/// `tables` object as decoded from the file) is given, the checksum is
/// checked against it, so old files verify with the checksum they were
/// written with.
void validateBackupEnvelope(
  BackupEnvelope envelope, {
  required int schemaVersion,
  Object? rawTables,
}) {
  if (envelope.applicationId != BackupFormat.applicationId) {
    _invalid('این فایل متعلق به سامانه حضور و غیاب نیست.');
  }
  final int? expectedSchema =
      BackupFormat.supportedSchemaByVersion[envelope.version];
  if (expectedSchema == null) {
    _invalid('نسخه فرمت فایل پشتیبان پشتیبانی نمی‌شود.');
  }
  if (envelope.schemaVersion != expectedSchema ||
      envelope.schemaVersion > schemaVersion) {
    _invalid('ساختار فایل پشتیبان با نسخه فعلی پایگاه داده سازگار نیست.');
  }
  final String actual = rawTables != null
      ? calculateRawChecksum(rawTables)
      : calculateBackupChecksum(envelope.tables);
  if (envelope.checksum != actual) {
    _invalid('محتوای فایل پشتیبان تغییر کرده یا ناقص است.');
  }
  _validateTables(envelope.tables);
}

void _validateTables(BackupTables tables) {
  if (tables.profiles.isEmpty) {
    _invalid('فایل پشتیبان هیچ پروفایلی ندارد.');
  }
  if (tables.appSettings.isEmpty) {
    _invalid('فایل پشتیبان تنظیمات برنامه را ندارد.');
  }

  final Set<int> profileIds = <int>{};
  for (final BackupProfile profile in tables.profiles) {
    if (profile.id <= 0 || !profileIds.add(profile.id)) {
      _invalid('شناسه پروفایل‌ها در فایل پشتیبان معتبر یا یکتا نیست.');
    }
    _validateText(
      profile.name,
      AppConstants.maxProfileNameLength,
      'نام پروفایل',
    );
    _validateOptional(profile.sport, 80, 'رشته پروفایل');
    _validateOptional(profile.baseName, 100, 'نام پایگاه');
    _validateOptional(profile.classHours, 40, 'ساعت کلاس');
    _validateOptional(profile.ageGroup, 50, 'رده سنی پروفایل');
  }

  final Set<int> userIds = <int>{};
  final Map<int, BackupUser> usersById = <int, BackupUser>{};
  for (final BackupUser user in tables.users) {
    if (user.id <= 0 || !userIds.add(user.id)) {
      _invalid('شناسه کاربران در فایل پشتیبان معتبر یا یکتا نیست.');
    }
    if (!profileIds.contains(user.profileId)) {
      _invalid('پروفایل مرتبط با یکی از کاربران وجود ندارد.');
    }
    _validateText(user.fullName, AppConstants.maxFullNameLength, 'نام کاربر');
    _validateText(
      user.ageGroup,
      AppConstants.maxAgeGroupLength,
      'رده سنی یا کادر',
    );
    _validateText(user.sport, 80, 'رشته کاربر');
    final String? code = user.nationalCode;
    // Format only. The check digit is enforced at input; a backup must
    // never be blocked by data already in the database.
    if (code != null && !RegExp(r'^\d{10}$').hasMatch(code)) {
      _invalid('کد ملی یکی از کاربران معتبر نیست.');
    }
    if (user.birthYear != null && !_isJalaliYear(user.birthYear!)) {
      _invalid('سال تولد یکی از کاربران معتبر نیست.');
    }
    if (user.entryYear != null && !_isJalaliYear(user.entryYear!)) {
      _invalid('سال ورود یکی از کاربران معتبر نیست.');
    }
    _validateOptional(user.size, 20, 'سایز کاربر');
    usersById[user.id] = user;
  }

  final Set<int> cardIds = <int>{};
  final Set<String> cardUids = <String>{};
  final Map<int, BackupNfcCard> cardsById = <int, BackupNfcCard>{};
  for (final BackupNfcCard card in tables.nfcCards) {
    if (card.id <= 0 || !cardIds.add(card.id)) {
      _invalid('شناسه کارت‌ها در فایل پشتیبان معتبر یا یکتا نیست.');
    }
    if (!userIds.contains(card.userId)) {
      _invalid('کارت مرتبط با یکی از کارت‌ها وجود ندارد.');
    }
    if (CardUid.normalize(card.uid) != card.uid || !cardUids.add(card.uid)) {
      _invalid('شناسه NFC کارت‌ها معتبر یا یکتا نیست.');
    }
    cardsById[card.id] = card;
  }

  final Set<int> attendanceIds = <int>{};
  final Set<String> attendanceKeys = <String>{};
  for (final BackupAttendanceRecord record in tables.attendanceRecords) {
    if (record.id <= 0 || !attendanceIds.add(record.id)) {
      _invalid('شناسه رکوردهای حضور در فایل پشتیبان معتبر یا یکتا نیست.');
    }
    final BackupUser? user = usersById[record.userId];
    final int? cardId = record.cardId;
    final BackupNfcCard? card = cardId == null ? null : cardsById[cardId];
    // A null cardId is valid for manual entries and for card swipes whose
    // card was later deleted (the foreign key is ON DELETE SET NULL).
    if (user == null ||
        !profileIds.contains(record.profileId) ||
        (cardId != null && card == null)) {
      _invalid(
        'کاربر، پروفایل یا کارت مرتبط با یکی از رکوردهای حضور وجود ندارد.',
      );
    }
    if ((card != null && card.userId != user.id) ||
        user.profileId != record.profileId) {
      _invalid(
        'کارت یا پروفایل یکی از رکوردهای حضور با کاربر آن مطابقت ندارد.',
      );
    }
    if (!_isLocalDate(record.checkInTime, record.dateOnly)) {
      _invalid('تاریخ یکی از رکوردهای حضور با زمان ورود آن مطابقت ندارد.');
    }
    final String key =
        '${record.userId}|${record.dateOnly}|${record.profileId}';
    if (!attendanceKeys.add(key)) {
      _invalid('در فایل پشتیبان رکورد حضور تکراری وجود دارد.');
    }
  }

  final Set<String> settingKeys = <String>{};
  for (final BackupSetting setting in tables.appSettings) {
    _validateText(setting.key, 64, 'کلید تنظیمات');
    if (!settingKeys.add(setting.key)) {
      _invalid('کلید تنظیمات در فایل پشتیبان تکراری است.');
    }
  }

  // License and device settings belong to the device, not the backup.
  final Set<String> requiredSettings = <String>{
    SettingKeys.monthlyTotalSessions,
    SettingKeys.organizationName,
  };
  if (!settingKeys.containsAll(requiredSettings)) {
    _invalid('فایل پشتیبان برخی تنظیمات ضروری برنامه را ندارد.');
  }

  final Set<int> scheduleIds = <int>{};
  for (final BackupScheduleVersion v in tables.scheduleVersions) {
    if (v.id <= 0 ||
        !scheduleIds.add(v.id) ||
        !profileIds.contains(v.profileId) ||
        DayKey.tryParse(v.effectiveFrom) == null ||
        v.weekdaysMask < 0 ||
        v.weekdaysMask > 127 ||
        v.expectedSessions < 0 ||
        v.expectedSessions > 31) {
      _invalid('برنامه کلاسی در فایل پشتیبان معتبر نیست.');
    }
  }

  final Set<int> overrideIds = <int>{};
  final Set<String> overrideKeys = <String>{};
  for (final BackupDayOverride o in tables.dayOverrides) {
    if (o.id <= 0 ||
        !overrideIds.add(o.id) ||
        !profileIds.contains(o.profileId) ||
        DayKey.tryParse(o.day) == null ||
        !const <String>{'closed', 'extra', 'held'}.contains(o.type) ||
        !overrideKeys.add('${o.profileId}|${o.day}') ||
        (o.note != null && o.note!.length > 200)) {
      _invalid('وضعیت روزها در فایل پشتیبان معتبر نیست.');
    }
  }

  final Set<int> periodIds = <int>{};
  for (final BackupMembershipPeriod m in tables.membershipPeriods) {
    final DayKey? start = DayKey.tryParse(m.startDay);
    final DayKey? end = m.endDay == null ? null : DayKey.tryParse(m.endDay!);
    final BackupUser? user = usersById[m.userId];
    if (m.id <= 0 ||
        !periodIds.add(m.id) ||
        user == null ||
        user.profileId != m.profileId ||
        start == null ||
        (m.endDay != null && (end == null || end.isBefore(start)))) {
      _invalid('دوره عضویت در فایل پشتیبان معتبر نیست.');
    }
  }

  final Set<int> auditIds = <int>{};
  for (final BackupAuditEntry a in tables.auditLog) {
    if (a.id <= 0 ||
        !auditIds.add(a.id) ||
        a.action.isEmpty ||
        a.action.length > 64 ||
        a.entity.isEmpty ||
        a.entity.length > 32) {
      _invalid('گزارش تغییرات در فایل پشتیبان معتبر نیست.');
    }
  }
}

void _validateOptional(String? value, int maxLength, String label) {
  if (value != null) _validateText(value, maxLength, label);
}

bool _isJalaliYear(int year) => year >= 1300 && year <= 1500;

void _validateText(String value, int maxLength, String label) {
  if (value.trim().isEmpty || value.length > maxLength) {
    _invalid('$label در فایل پشتیبان معتبر نیست.');
  }
}

bool _isLocalDate(DateTime checkInTime, String dateOnly) {
  final DateTime local = checkInTime.toLocal();
  final String expected =
      '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
  return dateOnly == expected;
}

Never _invalid(String message) {
  throw ValidationFailure(<String, String>{
    'backup': message,
  }, message: message);
}
