// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'backup_payload.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

BackupProfile _$BackupProfileFromJson(Map<String, dynamic> json) =>
    $checkedCreate(
      'BackupProfile',
      json,
      ($checkedConvert) {
        $checkKeys(
          json,
          allowedKeys: const [
            'id',
            'name',
            'is_active',
            'created_at',
            'sport',
            'base_name',
            'class_hours',
            'age_group',
          ],
        );
        final val = BackupProfile(
          id: $checkedConvert('id', (v) => (v as num).toInt()),
          name: $checkedConvert('name', (v) => v as String),
          isActive: $checkedConvert('is_active', (v) => v as bool),
          createdAt: $checkedConvert(
            'created_at',
            (v) => DateTime.parse(v as String),
          ),
          sport: $checkedConvert('sport', (v) => v as String?),
          baseName: $checkedConvert('base_name', (v) => v as String?),
          classHours: $checkedConvert('class_hours', (v) => v as String?),
          ageGroup: $checkedConvert('age_group', (v) => v as String?),
        );
        return val;
      },
      fieldKeyMap: const {
        'isActive': 'is_active',
        'createdAt': 'created_at',
        'baseName': 'base_name',
        'classHours': 'class_hours',
        'ageGroup': 'age_group',
      },
    );

Map<String, dynamic> _$BackupProfileToJson(BackupProfile instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'is_active': instance.isActive,
      'created_at': instance.createdAt.toIso8601String(),
      'sport': instance.sport,
      'base_name': instance.baseName,
      'class_hours': instance.classHours,
      'age_group': instance.ageGroup,
    };

BackupUser _$BackupUserFromJson(Map<String, dynamic> json) => $checkedCreate(
  'BackupUser',
  json,
  ($checkedConvert) {
    $checkKeys(
      json,
      allowedKeys: const [
        'id',
        'profile_id',
        'full_name',
        'age_group',
        'sport',
        'is_active',
        'created_at',
        'national_code',
        'birth_year',
        'size',
        'entry_year',
        'is_selected',
      ],
    );
    final val = BackupUser(
      id: $checkedConvert('id', (v) => (v as num).toInt()),
      profileId: $checkedConvert('profile_id', (v) => (v as num).toInt()),
      fullName: $checkedConvert('full_name', (v) => v as String),
      ageGroup: $checkedConvert('age_group', (v) => v as String),
      sport: $checkedConvert('sport', (v) => v as String),
      isActive: $checkedConvert('is_active', (v) => v as bool),
      createdAt: $checkedConvert(
        'created_at',
        (v) => DateTime.parse(v as String),
      ),
      nationalCode: $checkedConvert('national_code', (v) => v as String?),
      birthYear: $checkedConvert('birth_year', (v) => (v as num?)?.toInt()),
      size: $checkedConvert('size', (v) => v as String?),
      entryYear: $checkedConvert('entry_year', (v) => (v as num?)?.toInt()),
      isSelected: $checkedConvert('is_selected', (v) => v as bool? ?? false),
    );
    return val;
  },
  fieldKeyMap: const {
    'profileId': 'profile_id',
    'fullName': 'full_name',
    'ageGroup': 'age_group',
    'isActive': 'is_active',
    'createdAt': 'created_at',
    'nationalCode': 'national_code',
    'birthYear': 'birth_year',
    'entryYear': 'entry_year',
    'isSelected': 'is_selected',
  },
);

Map<String, dynamic> _$BackupUserToJson(BackupUser instance) =>
    <String, dynamic>{
      'id': instance.id,
      'profile_id': instance.profileId,
      'full_name': instance.fullName,
      'age_group': instance.ageGroup,
      'sport': instance.sport,
      'is_active': instance.isActive,
      'created_at': instance.createdAt.toIso8601String(),
      'national_code': instance.nationalCode,
      'birth_year': instance.birthYear,
      'size': instance.size,
      'entry_year': instance.entryYear,
      'is_selected': instance.isSelected,
    };

BackupNfcCard _$BackupNfcCardFromJson(Map<String, dynamic> json) =>
    $checkedCreate(
      'BackupNfcCard',
      json,
      ($checkedConvert) {
        $checkKeys(
          json,
          allowedKeys: const [
            'id',
            'uid',
            'user_id',
            'is_active',
            'created_at',
          ],
        );
        final val = BackupNfcCard(
          id: $checkedConvert('id', (v) => (v as num).toInt()),
          uid: $checkedConvert('uid', (v) => v as String),
          userId: $checkedConvert('user_id', (v) => (v as num).toInt()),
          isActive: $checkedConvert('is_active', (v) => v as bool),
          createdAt: $checkedConvert(
            'created_at',
            (v) => DateTime.parse(v as String),
          ),
        );
        return val;
      },
      fieldKeyMap: const {
        'userId': 'user_id',
        'isActive': 'is_active',
        'createdAt': 'created_at',
      },
    );

Map<String, dynamic> _$BackupNfcCardToJson(BackupNfcCard instance) =>
    <String, dynamic>{
      'id': instance.id,
      'uid': instance.uid,
      'user_id': instance.userId,
      'is_active': instance.isActive,
      'created_at': instance.createdAt.toIso8601String(),
    };

BackupAttendanceRecord _$BackupAttendanceRecordFromJson(
  Map<String, dynamic> json,
) => $checkedCreate(
  'BackupAttendanceRecord',
  json,
  ($checkedConvert) {
    $checkKeys(
      json,
      allowedKeys: const [
        'id',
        'user_id',
        'profile_id',
        'card_id',
        'check_in_time',
        'date_only',
        'is_manual_entry',
        'note',
      ],
    );
    final val = BackupAttendanceRecord(
      id: $checkedConvert('id', (v) => (v as num).toInt()),
      userId: $checkedConvert('user_id', (v) => (v as num).toInt()),
      profileId: $checkedConvert('profile_id', (v) => (v as num).toInt()),
      cardId: $checkedConvert('card_id', (v) => (v as num?)?.toInt()),
      checkInTime: $checkedConvert(
        'check_in_time',
        (v) => DateTime.parse(v as String),
      ),
      dateOnly: $checkedConvert('date_only', (v) => v as String),
      isManualEntry: $checkedConvert('is_manual_entry', (v) => v as bool),
      note: $checkedConvert('note', (v) => v as String?),
    );
    return val;
  },
  fieldKeyMap: const {
    'userId': 'user_id',
    'profileId': 'profile_id',
    'cardId': 'card_id',
    'checkInTime': 'check_in_time',
    'dateOnly': 'date_only',
    'isManualEntry': 'is_manual_entry',
  },
);

Map<String, dynamic> _$BackupAttendanceRecordToJson(
  BackupAttendanceRecord instance,
) => <String, dynamic>{
  'id': instance.id,
  'user_id': instance.userId,
  'profile_id': instance.profileId,
  'card_id': instance.cardId,
  'check_in_time': instance.checkInTime.toIso8601String(),
  'date_only': instance.dateOnly,
  'is_manual_entry': instance.isManualEntry,
  'note': instance.note,
};

BackupSetting _$BackupSettingFromJson(Map<String, dynamic> json) =>
    $checkedCreate('BackupSetting', json, ($checkedConvert) {
      $checkKeys(json, allowedKeys: const ['key', 'value', 'updated_at']);
      final val = BackupSetting(
        key: $checkedConvert('key', (v) => v as String),
        value: $checkedConvert('value', (v) => v as String),
        updatedAt: $checkedConvert(
          'updated_at',
          (v) => DateTime.parse(v as String),
        ),
      );
      return val;
    }, fieldKeyMap: const {'updatedAt': 'updated_at'});

Map<String, dynamic> _$BackupSettingToJson(BackupSetting instance) =>
    <String, dynamic>{
      'key': instance.key,
      'value': instance.value,
      'updated_at': instance.updatedAt.toIso8601String(),
    };

BackupTables _$BackupTablesFromJson(
  Map<String, dynamic> json,
) => $checkedCreate(
  'BackupTables',
  json,
  ($checkedConvert) {
    $checkKeys(
      json,
      allowedKeys: const [
        'profiles',
        'users',
        'nfc_cards',
        'attendance_records',
        'app_settings',
        'schedule_versions',
        'day_overrides',
        'membership_periods',
        'audit_log',
      ],
    );
    final val = BackupTables(
      profiles: $checkedConvert(
        'profiles',
        (v) => (v as List<dynamic>)
            .map((e) => BackupProfile.fromJson(e as Map<String, dynamic>))
            .toList(),
      ),
      users: $checkedConvert(
        'users',
        (v) => (v as List<dynamic>)
            .map((e) => BackupUser.fromJson(e as Map<String, dynamic>))
            .toList(),
      ),
      nfcCards: $checkedConvert(
        'nfc_cards',
        (v) => (v as List<dynamic>)
            .map((e) => BackupNfcCard.fromJson(e as Map<String, dynamic>))
            .toList(),
      ),
      attendanceRecords: $checkedConvert(
        'attendance_records',
        (v) => (v as List<dynamic>)
            .map(
              (e) => BackupAttendanceRecord.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
      ),
      appSettings: $checkedConvert(
        'app_settings',
        (v) => (v as List<dynamic>)
            .map((e) => BackupSetting.fromJson(e as Map<String, dynamic>))
            .toList(),
      ),
      scheduleVersions: $checkedConvert(
        'schedule_versions',
        (v) =>
            (v as List<dynamic>?)
                ?.map(
                  (e) =>
                      BackupScheduleVersion.fromJson(e as Map<String, dynamic>),
                )
                .toList() ??
            [],
      ),
      dayOverrides: $checkedConvert(
        'day_overrides',
        (v) =>
            (v as List<dynamic>?)
                ?.map(
                  (e) => BackupDayOverride.fromJson(e as Map<String, dynamic>),
                )
                .toList() ??
            [],
      ),
      membershipPeriods: $checkedConvert(
        'membership_periods',
        (v) =>
            (v as List<dynamic>?)
                ?.map(
                  (e) => BackupMembershipPeriod.fromJson(
                    e as Map<String, dynamic>,
                  ),
                )
                .toList() ??
            [],
      ),
      auditLog: $checkedConvert(
        'audit_log',
        (v) =>
            (v as List<dynamic>?)
                ?.map(
                  (e) => BackupAuditEntry.fromJson(e as Map<String, dynamic>),
                )
                .toList() ??
            [],
      ),
    );
    return val;
  },
  fieldKeyMap: const {
    'nfcCards': 'nfc_cards',
    'attendanceRecords': 'attendance_records',
    'appSettings': 'app_settings',
    'scheduleVersions': 'schedule_versions',
    'dayOverrides': 'day_overrides',
    'membershipPeriods': 'membership_periods',
    'auditLog': 'audit_log',
  },
);

Map<String, dynamic> _$BackupTablesToJson(BackupTables instance) =>
    <String, dynamic>{
      'profiles': instance.profiles.map((e) => e.toJson()).toList(),
      'users': instance.users.map((e) => e.toJson()).toList(),
      'nfc_cards': instance.nfcCards.map((e) => e.toJson()).toList(),
      'attendance_records': instance.attendanceRecords
          .map((e) => e.toJson())
          .toList(),
      'app_settings': instance.appSettings.map((e) => e.toJson()).toList(),
      'schedule_versions': instance.scheduleVersions
          .map((e) => e.toJson())
          .toList(),
      'day_overrides': instance.dayOverrides.map((e) => e.toJson()).toList(),
      'membership_periods': instance.membershipPeriods
          .map((e) => e.toJson())
          .toList(),
      'audit_log': instance.auditLog.map((e) => e.toJson()).toList(),
    };

BackupScheduleVersion _$BackupScheduleVersionFromJson(
  Map<String, dynamic> json,
) => $checkedCreate(
  'BackupScheduleVersion',
  json,
  ($checkedConvert) {
    $checkKeys(
      json,
      allowedKeys: const [
        'id',
        'profile_id',
        'effective_from',
        'weekdays_mask',
        'expected_sessions',
        'created_at',
      ],
    );
    final val = BackupScheduleVersion(
      id: $checkedConvert('id', (v) => (v as num).toInt()),
      profileId: $checkedConvert('profile_id', (v) => (v as num).toInt()),
      effectiveFrom: $checkedConvert('effective_from', (v) => v as String),
      weekdaysMask: $checkedConvert('weekdays_mask', (v) => (v as num).toInt()),
      expectedSessions: $checkedConvert(
        'expected_sessions',
        (v) => (v as num).toInt(),
      ),
      createdAt: $checkedConvert(
        'created_at',
        (v) => DateTime.parse(v as String),
      ),
    );
    return val;
  },
  fieldKeyMap: const {
    'profileId': 'profile_id',
    'effectiveFrom': 'effective_from',
    'weekdaysMask': 'weekdays_mask',
    'expectedSessions': 'expected_sessions',
    'createdAt': 'created_at',
  },
);

Map<String, dynamic> _$BackupScheduleVersionToJson(
  BackupScheduleVersion instance,
) => <String, dynamic>{
  'id': instance.id,
  'profile_id': instance.profileId,
  'effective_from': instance.effectiveFrom,
  'weekdays_mask': instance.weekdaysMask,
  'expected_sessions': instance.expectedSessions,
  'created_at': instance.createdAt.toIso8601String(),
};

BackupDayOverride _$BackupDayOverrideFromJson(Map<String, dynamic> json) =>
    $checkedCreate(
      'BackupDayOverride',
      json,
      ($checkedConvert) {
        $checkKeys(
          json,
          allowedKeys: const [
            'id',
            'profile_id',
            'day',
            'type',
            'note',
            'created_at',
          ],
        );
        final val = BackupDayOverride(
          id: $checkedConvert('id', (v) => (v as num).toInt()),
          profileId: $checkedConvert('profile_id', (v) => (v as num).toInt()),
          day: $checkedConvert('day', (v) => v as String),
          type: $checkedConvert('type', (v) => v as String),
          createdAt: $checkedConvert(
            'created_at',
            (v) => DateTime.parse(v as String),
          ),
          note: $checkedConvert('note', (v) => v as String?),
        );
        return val;
      },
      fieldKeyMap: const {'profileId': 'profile_id', 'createdAt': 'created_at'},
    );

Map<String, dynamic> _$BackupDayOverrideToJson(BackupDayOverride instance) =>
    <String, dynamic>{
      'id': instance.id,
      'profile_id': instance.profileId,
      'day': instance.day,
      'type': instance.type,
      'note': instance.note,
      'created_at': instance.createdAt.toIso8601String(),
    };

BackupMembershipPeriod _$BackupMembershipPeriodFromJson(
  Map<String, dynamic> json,
) => $checkedCreate(
  'BackupMembershipPeriod',
  json,
  ($checkedConvert) {
    $checkKeys(
      json,
      allowedKeys: const [
        'id',
        'user_id',
        'profile_id',
        'start_day',
        'end_day',
      ],
    );
    final val = BackupMembershipPeriod(
      id: $checkedConvert('id', (v) => (v as num).toInt()),
      userId: $checkedConvert('user_id', (v) => (v as num).toInt()),
      profileId: $checkedConvert('profile_id', (v) => (v as num).toInt()),
      startDay: $checkedConvert('start_day', (v) => v as String),
      endDay: $checkedConvert('end_day', (v) => v as String?),
    );
    return val;
  },
  fieldKeyMap: const {
    'userId': 'user_id',
    'profileId': 'profile_id',
    'startDay': 'start_day',
    'endDay': 'end_day',
  },
);

Map<String, dynamic> _$BackupMembershipPeriodToJson(
  BackupMembershipPeriod instance,
) => <String, dynamic>{
  'id': instance.id,
  'user_id': instance.userId,
  'profile_id': instance.profileId,
  'start_day': instance.startDay,
  'end_day': instance.endDay,
};

BackupAuditEntry _$BackupAuditEntryFromJson(Map<String, dynamic> json) =>
    $checkedCreate('BackupAuditEntry', json, ($checkedConvert) {
      $checkKeys(
        json,
        allowedKeys: const [
          'id',
          'at',
          'action',
          'profile_id',
          'entity',
          'entity_id',
          'before',
          'after',
        ],
      );
      final val = BackupAuditEntry(
        id: $checkedConvert('id', (v) => (v as num).toInt()),
        at: $checkedConvert('at', (v) => DateTime.parse(v as String)),
        action: $checkedConvert('action', (v) => v as String),
        entity: $checkedConvert('entity', (v) => v as String),
        profileId: $checkedConvert('profile_id', (v) => (v as num?)?.toInt()),
        entityId: $checkedConvert('entity_id', (v) => v as String?),
        before: $checkedConvert('before', (v) => v as String?),
        after: $checkedConvert('after', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'profileId': 'profile_id', 'entityId': 'entity_id'});

Map<String, dynamic> _$BackupAuditEntryToJson(BackupAuditEntry instance) =>
    <String, dynamic>{
      'id': instance.id,
      'at': instance.at.toIso8601String(),
      'action': instance.action,
      'profile_id': instance.profileId,
      'entity': instance.entity,
      'entity_id': instance.entityId,
      'before': instance.before,
      'after': instance.after,
    };

BackupEnvelope _$BackupEnvelopeFromJson(Map<String, dynamic> json) =>
    $checkedCreate(
      'BackupEnvelope',
      json,
      ($checkedConvert) {
        $checkKeys(
          json,
          allowedKeys: const [
            'application_id',
            'version',
            'schema_version',
            'created_at',
            'checksum',
            'tables',
          ],
        );
        final val = BackupEnvelope(
          applicationId: $checkedConvert('application_id', (v) => v as String),
          version: $checkedConvert('version', (v) => (v as num).toInt()),
          schemaVersion: $checkedConvert(
            'schema_version',
            (v) => (v as num).toInt(),
          ),
          createdAt: $checkedConvert(
            'created_at',
            (v) => DateTime.parse(v as String),
          ),
          checksum: $checkedConvert('checksum', (v) => v as String),
          tables: $checkedConvert(
            'tables',
            (v) => BackupTables.fromJson(v as Map<String, dynamic>),
          ),
        );
        return val;
      },
      fieldKeyMap: const {
        'applicationId': 'application_id',
        'schemaVersion': 'schema_version',
        'createdAt': 'created_at',
      },
    );

Map<String, dynamic> _$BackupEnvelopeToJson(BackupEnvelope instance) =>
    <String, dynamic>{
      'application_id': instance.applicationId,
      'version': instance.version,
      'schema_version': instance.schemaVersion,
      'created_at': instance.createdAt.toIso8601String(),
      'checksum': instance.checksum,
      'tables': instance.tables.toJson(),
    };
