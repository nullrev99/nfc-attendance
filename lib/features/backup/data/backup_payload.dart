import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:json_annotation/json_annotation.dart';

part 'backup_payload.g.dart';

abstract final class BackupFormat {
  static const String applicationId = 'nfc_attendance';

  /// Current format written by this app.
  ///
  /// * 1: schema v2 (profiles, users, cards, attendance, settings).
  /// * 2: schema v3 (adds form fields, schedules, day overrides, membership
  ///   periods and the audit log; license/device settings are not exported).
  static const int version = 2;

  /// Formats this app can restore, mapped to the schema they were written
  /// from. Old backups are upgraded in memory on restore.
  static const Map<int, int> supportedSchemaByVersion = <int, int>{1: 2, 2: 3};

  /// Settings that belong to this device and are never exported or restored.
  static const Set<String> deviceBoundSettings = <String>{
    'license_key',
    'license_expiry_date',
    'device_id',
  };
  static const int maxFileBytes = 64 * 1024 * 1024;
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupProfile {
  const BackupProfile({
    required this.id,
    required this.name,
    required this.isActive,
    required this.createdAt,
    this.sport,
    this.baseName,
    this.classHours,
    this.ageGroup,
  });

  factory BackupProfile.fromJson(Map<String, dynamic> json) =>
      _$BackupProfileFromJson(json);

  final int id;
  final String name;
  final bool isActive;
  final DateTime createdAt;
  final String? sport;
  final String? baseName;
  final String? classHours;
  final String? ageGroup;

  Map<String, dynamic> toJson() => _$BackupProfileToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupUser {
  const BackupUser({
    required this.id,
    required this.profileId,
    required this.fullName,
    required this.ageGroup,
    required this.sport,
    required this.isActive,
    required this.createdAt,
    this.nationalCode,
    this.birthYear,
    this.size,
    this.entryYear,
    this.isSelected = false,
  });

  factory BackupUser.fromJson(Map<String, dynamic> json) =>
      _$BackupUserFromJson(json);

  final int id;
  final int profileId;
  final String fullName;
  final String ageGroup;
  final String sport;
  final bool isActive;
  final DateTime createdAt;
  final String? nationalCode;
  final int? birthYear;
  final String? size;
  final int? entryYear;
  @JsonKey(defaultValue: false)
  final bool isSelected;

  Map<String, dynamic> toJson() => _$BackupUserToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupNfcCard {
  const BackupNfcCard({
    required this.id,
    required this.uid,
    required this.userId,
    required this.isActive,
    required this.createdAt,
  });

  factory BackupNfcCard.fromJson(Map<String, dynamic> json) =>
      _$BackupNfcCardFromJson(json);

  final int id;
  final String uid;
  final int userId;
  final bool isActive;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => _$BackupNfcCardToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupAttendanceRecord {
  const BackupAttendanceRecord({
    required this.id,
    required this.userId,
    required this.profileId,
    required this.cardId,
    required this.checkInTime,
    required this.dateOnly,
    required this.isManualEntry,
    this.note,
  });

  factory BackupAttendanceRecord.fromJson(Map<String, dynamic> json) =>
      _$BackupAttendanceRecordFromJson(json);

  final int id;
  final int userId;
  final int profileId;
  final int? cardId;
  final DateTime checkInTime;
  final String dateOnly;
  final bool isManualEntry;
  final String? note;

  Map<String, dynamic> toJson() => _$BackupAttendanceRecordToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupSetting {
  const BackupSetting({
    required this.key,
    required this.value,
    required this.updatedAt,
  });

  factory BackupSetting.fromJson(Map<String, dynamic> json) =>
      _$BackupSettingFromJson(json);

  final String key;
  final String value;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => _$BackupSettingToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupTables {
  const BackupTables({
    required this.profiles,
    required this.users,
    required this.nfcCards,
    required this.attendanceRecords,
    required this.appSettings,
    this.scheduleVersions = const <BackupScheduleVersion>[],
    this.dayOverrides = const <BackupDayOverride>[],
    this.membershipPeriods = const <BackupMembershipPeriod>[],
    this.auditLog = const <BackupAuditEntry>[],
  });

  factory BackupTables.fromJson(Map<String, dynamic> json) =>
      _$BackupTablesFromJson(json);

  final List<BackupProfile> profiles;
  final List<BackupUser> users;
  final List<BackupNfcCard> nfcCards;
  final List<BackupAttendanceRecord> attendanceRecords;
  final List<BackupSetting> appSettings;
  @JsonKey(defaultValue: <BackupScheduleVersion>[])
  final List<BackupScheduleVersion> scheduleVersions;
  @JsonKey(defaultValue: <BackupDayOverride>[])
  final List<BackupDayOverride> dayOverrides;
  @JsonKey(defaultValue: <BackupMembershipPeriod>[])
  final List<BackupMembershipPeriod> membershipPeriods;
  @JsonKey(defaultValue: <BackupAuditEntry>[])
  final List<BackupAuditEntry> auditLog;

  Map<String, dynamic> toJson() => _$BackupTablesToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupScheduleVersion {
  const BackupScheduleVersion({
    required this.id,
    required this.profileId,
    required this.effectiveFrom,
    required this.weekdaysMask,
    required this.expectedSessions,
    required this.createdAt,
  });

  factory BackupScheduleVersion.fromJson(Map<String, dynamic> json) =>
      _$BackupScheduleVersionFromJson(json);

  final int id;
  final int profileId;
  final String effectiveFrom;
  final int weekdaysMask;
  final int expectedSessions;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => _$BackupScheduleVersionToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupDayOverride {
  const BackupDayOverride({
    required this.id,
    required this.profileId,
    required this.day,
    required this.type,
    required this.createdAt,
    this.note,
  });

  factory BackupDayOverride.fromJson(Map<String, dynamic> json) =>
      _$BackupDayOverrideFromJson(json);

  final int id;
  final int profileId;
  final String day;
  final String type;
  final String? note;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => _$BackupDayOverrideToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupMembershipPeriod {
  const BackupMembershipPeriod({
    required this.id,
    required this.userId,
    required this.profileId,
    required this.startDay,
    this.endDay,
  });

  factory BackupMembershipPeriod.fromJson(Map<String, dynamic> json) =>
      _$BackupMembershipPeriodFromJson(json);

  final int id;
  final int userId;
  final int profileId;
  final String startDay;
  final String? endDay;

  Map<String, dynamic> toJson() => _$BackupMembershipPeriodToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupAuditEntry {
  const BackupAuditEntry({
    required this.id,
    required this.at,
    required this.action,
    required this.entity,
    this.profileId,
    this.entityId,
    this.before,
    this.after,
  });

  factory BackupAuditEntry.fromJson(Map<String, dynamic> json) =>
      _$BackupAuditEntryFromJson(json);

  final int id;
  final DateTime at;
  final String action;
  final int? profileId;
  final String entity;
  final String? entityId;
  final String? before;
  final String? after;

  Map<String, dynamic> toJson() => _$BackupAuditEntryToJson(this);
}

@JsonSerializable(
  checked: true,
  explicitToJson: true,
  disallowUnrecognizedKeys: true,
  fieldRename: FieldRename.snake,
)
final class BackupEnvelope {
  const BackupEnvelope({
    required this.applicationId,
    required this.version,
    required this.schemaVersion,
    required this.createdAt,
    required this.checksum,
    required this.tables,
  });

  factory BackupEnvelope.fromJson(Map<String, dynamic> json) =>
      _$BackupEnvelopeFromJson(json);

  final String applicationId;
  final int version;
  final int schemaVersion;
  final DateTime createdAt;
  final String checksum;
  final BackupTables tables;

  Map<String, dynamic> toJson() => _$BackupEnvelopeToJson(this);
}

String calculateBackupChecksum(BackupTables tables) =>
    calculateRawChecksum(tables.toJson());

/// Checksum over the `tables` object exactly as it was decoded from the file.
/// Used on restore so that older formats, whose JSON lacks the newer keys,
/// still verify against the checksum they were written with.
String calculateRawChecksum(Object? rawTables) =>
    sha256.convert(utf8.encode(jsonEncode(rawTables))).toString();
