import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/constants/app_constants.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/core/errors/result.dart';
import 'package:nfc_attendance/features/backup/data/backup_payload.dart';
import 'package:nfc_attendance/features/backup/data/backup_validator.dart';
import 'package:nfc_attendance/features/backup/data/json_backup_service.dart';
import 'package:nfc_attendance/features/backup/domain/backup_entity.dart';
import 'package:nfc_attendance/features/profiles/data/drift_profiles_repository.dart';
import 'package:nfc_attendance/features/profiles/domain/profile_entity.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late AppDatabase db;
  late JsonBackupService service;
  late int profileId;
  late int userId;
  late int cardId;
  late int attendanceId;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('nfc_json_backup_test_');
    final File dbFile = File(
      p.join(tempDir.path, AppConstants.databaseFileName),
    );
    db = AppDatabase.forTesting(NativeDatabase(dbFile));
    final Profile profile = await db.select(db.profiles).getSingle();
    profileId = profile.id;
    userId = await db
        .into(db.users)
        .insert(
          UsersCompanion.insert(
            profileId: profileId,
            fullName: 'علیرضا محمدی',
            ageGroup: 'جوان',
            sport: 'فوتبال',
          ),
        );
    cardId = await db
        .into(db.nfcCards)
        .insert(NfcCardsCompanion.insert(uid: 'AABBCCDD', userId: userId));
    final DateTime checkIn = DateTime(2026, 11, 27, 8, 30);
    attendanceId = await db
        .into(db.attendanceRecords)
        .insert(
          AttendanceRecordsCompanion.insert(
            userId: userId,
            profileId: profileId,
            cardId: Value(cardId),
            checkInTime: checkIn,
            dateOnly: '2026-11-27',
          ),
        );
    await (db.update(db.appSettings)
          ..where((row) => row.key.equals(SettingKeys.organizationName)))
        .write(const AppSettingsCompanion(value: Value('باشگاه آزمایشی')));
    await db
        .into(db.appSettings)
        .insert(
          AppSettingsCompanion.insert(
            key: 'custom_setting',
            value: 'مقدار سفارشی',
          ),
        );

    service = JsonBackupService(
      dbProvider: () => db,
      documentsDirectoryProvider: () async => tempDir,
    );
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('JsonBackupService', () {
    test('creates a complete checked JSON backup and lists it', () async {
      final Result<BackupFileInfo> createRes = await service.createBackup();
      expect(createRes.isSuccess, isTrue);
      final BackupFileInfo info = createRes.valueOrNull!;
      expect(
        info.fileName,
        matches(RegExp(r'^Backup_\d{4}_\d{2}_\d{2}\.json$')),
      );
      expect(info.sizeBytes, greaterThan(0));

      final BackupEnvelope envelope = await _readEnvelope(File(info.path));
      validateBackupEnvelope(envelope, schemaVersion: db.schemaVersion);
      expect(envelope.tables.profiles, hasLength(1));
      expect(envelope.tables.users, hasLength(1));
      expect(envelope.tables.nfcCards, hasLength(1));
      expect(envelope.tables.attendanceRecords, hasLength(1));
      // License key, expiry and device id stay on the device (format 2).
      expect(envelope.tables.appSettings, hasLength(4));
      expect(
        envelope.tables.appSettings.map((BackupSetting s) => s.key),
        isNot(containsAll(<String>[SettingKeys.licenseKey])),
      );
      expect(
        envelope.tables.appSettings.map((BackupSetting s) => s.key),
        isNot(contains(SettingKeys.deviceId)),
      );
      expect(
        envelope.tables.appSettings.any((row) => row.key == 'custom_setting'),
        isTrue,
      );

      expect((await service.verifyBackup(info.path)).valueOrNull, isTrue);
      expect((await service.listBackups()).valueOrNull, hasLength(1));
    });

    test('rejects malformed JSON without changing current data', () async {
      final File corrupt = File(p.join(tempDir.path, 'corrupt.json'));
      await corrupt.writeAsString('{"broken":');

      expect((await service.verifyBackup(corrupt.path)).valueOrNull, isFalse);
      final Result<void> restoreRes = await service.restoreBackup(corrupt.path);
      expect(restoreRes.isFailure, isTrue);
      expect(restoreRes.failureOrNull, isA<ValidationFailure>());
      expect(await db.select(db.users).get(), hasLength(1));
    });

    test('rejects tampered data using the checksum', () async {
      final BackupFileInfo backup = (await service.createBackup()).valueOrNull!;
      final File file = File(backup.path);
      final BackupEnvelope envelope = await _readEnvelope(file);
      final Map<String, dynamic> json = envelope.toJson();
      final List<dynamic> users = json['tables']['users'] as List<dynamic>;
      (users.first as Map<String, dynamic>)['full_name'] = 'دستکاری شده';
      await file.writeAsString(jsonEncode(json), flush: true);

      expect((await service.verifyBackup(file.path)).valueOrNull, isFalse);
      expect((await service.restoreBackup(file.path)).isFailure, isTrue);
      expect((await db.select(db.users).get()).single.fullName, 'علیرضا محمدی');
    });

    test(
      'restores every table and creates a pre-restore safety backup',
      () async {
        final BackupFileInfo backup =
            (await service.createBackup()).valueOrNull!;
        await db
            .update(db.users)
            .write(const UsersCompanion(fullName: Value('نام تغییرکرده')));
        final int secondProfileId = await db
            .into(db.profiles)
            .insert(ProfilesCompanion.insert(name: 'پروفایل دوم'));
        final int secondUserId = await db
            .into(db.users)
            .insert(
              UsersCompanion.insert(
                profileId: secondProfileId,
                fullName: 'بازیکن دوم',
                ageGroup: 'کودک',
                sport: 'شنا',
              ),
            );
        await db
            .into(db.nfcCards)
            .insert(
              NfcCardsCompanion.insert(uid: '11223344', userId: secondUserId),
            );
        await db
            .into(db.appSettings)
            .insert(
              AppSettingsCompanion.insert(
                key: 'temporary_setting',
                value: 'موقت',
              ),
            );

        final Result<void> restoreRes = await service.restoreBackup(
          backup.path,
        );
        expect(restoreRes.isSuccess, isTrue);
        expect(await db.select(db.profiles).get(), hasLength(1));
        expect(await db.select(db.users).get(), hasLength(1));
        expect(await db.select(db.nfcCards).get(), hasLength(1));
        expect(await db.select(db.attendanceRecords).get(), hasLength(1));
        expect(await db.select(db.appSettings).get(), hasLength(7));
        expect((await db.select(db.users).get()).single.id, userId);
        expect(
          (await db.select(db.users).get()).single.fullName,
          'علیرضا محمدی',
        );
        expect((await db.select(db.nfcCards).get()).single.id, cardId);
        expect(
          (await db.select(db.attendanceRecords).get()).single.id,
          attendanceId,
        );
        expect(
          (await db.select(db.appSettings).get())
              .singleWhere((row) => row.key == SettingKeys.organizationName)
              .value,
          'باشگاه آزمایشی',
        );

        final List<BackupFileInfo> safety = (await service.listBackups())
            .valueOrNull!
            .where((info) => info.fileName.startsWith('PreRestoreSafety_'))
            .toList();
        expect(safety, hasLength(1));
        expect(
          (await service.verifyBackup(safety.single.path)).valueOrNull,
          isTrue,
        );
        final BackupEnvelope safetyEnvelope = await _readEnvelope(
          File(safety.single.path),
        );
        expect(safetyEnvelope.tables.users, hasLength(2));
        expect(safetyEnvelope.tables.profiles, hasLength(2));
      },
    );

    test('restores legacy backups without an active profile setting', () async {
      final BackupFileInfo backup = (await service.createBackup()).valueOrNull!;
      final BackupEnvelope envelope = await _readEnvelope(File(backup.path));
      final BackupTables legacyTables = BackupTables(
        profiles: envelope.tables.profiles,
        users: envelope.tables.users,
        nfcCards: envelope.tables.nfcCards,
        attendanceRecords: envelope.tables.attendanceRecords,
        appSettings: envelope.tables.appSettings
            .where(
              (BackupSetting setting) =>
                  setting.key != SettingKeys.activeProfileId,
            )
            .toList(growable: false),
      );
      final File legacyFile = File(p.join(tempDir.path, 'legacy.json'));
      await _writeEnvelope(
        legacyFile,
        BackupEnvelope(
          applicationId: envelope.applicationId,
          version: envelope.version,
          schemaVersion: envelope.schemaVersion,
          createdAt: envelope.createdAt,
          checksum: '',
          tables: legacyTables,
        ),
      );

      expect((await service.verifyBackup(legacyFile.path)).valueOrNull, isTrue);
      expect((await service.restoreBackup(legacyFile.path)).isSuccess, isTrue);
      expect(
        (await db.select(db.appSettings).get()).any(
          (AppSetting row) => row.key == SettingKeys.activeProfileId,
        ),
        isFalse,
      );
      final ProfileEntity? active = await DriftProfilesRepository(
        db,
      ).watchActiveProfile().first;
      expect(active?.id, profileId);
    });

    test(
      'rejects broken foreign keys even with a recalculated checksum',
      () async {
        final BackupFileInfo backup =
            (await service.createBackup()).valueOrNull!;
        final BackupEnvelope envelope = await _readEnvelope(File(backup.path));
        final BackupUser user = envelope.tables.users.single;
        final BackupEnvelope invalid = BackupEnvelope(
          applicationId: envelope.applicationId,
          version: envelope.version,
          schemaVersion: envelope.schemaVersion,
          createdAt: envelope.createdAt,
          checksum: '',
          tables: BackupTables(
            profiles: envelope.tables.profiles,
            users: <BackupUser>[
              BackupUser(
                id: user.id,
                profileId: 999,
                fullName: user.fullName,
                ageGroup: user.ageGroup,
                sport: user.sport,
                isActive: user.isActive,
                createdAt: user.createdAt,
              ),
            ],
            nfcCards: envelope.tables.nfcCards,
            attendanceRecords: envelope.tables.attendanceRecords,
            appSettings: envelope.tables.appSettings,
          ),
        );
        final File invalidFile = File(p.join(tempDir.path, 'invalid_fk.json'));
        await _writeEnvelope(invalidFile, invalid);

        expect(
          (await service.verifyBackup(invalidFile.path)).valueOrNull,
          isFalse,
        );
        expect(
          (await service.restoreBackup(invalidFile.path)).isFailure,
          isTrue,
        );
        expect(await db.select(db.users).get(), hasLength(1));
      },
    );

    test('rejects a backup from an incompatible database schema', () async {
      final BackupFileInfo backup = (await service.createBackup()).valueOrNull!;
      final BackupEnvelope envelope = await _readEnvelope(File(backup.path));
      final File future = File(p.join(tempDir.path, 'future_schema.json'));
      await _writeEnvelope(
        future,
        BackupEnvelope(
          applicationId: envelope.applicationId,
          version: envelope.version,
          schemaVersion: envelope.schemaVersion + 1,
          createdAt: envelope.createdAt,
          checksum: envelope.checksum,
          tables: envelope.tables,
        ),
      );

      expect((await service.verifyBackup(future.path)).valueOrNull, isFalse);
      expect((await service.restoreBackup(future.path)).isFailure, isTrue);
    });

    test(
      'rolls back all deletes and inserts when transaction insertion fails',
      () async {
        final BackupFileInfo backup =
            (await service.createBackup()).valueOrNull!;
        await db
            .update(db.users)
            .write(
              const UsersCompanion(
                fullName: Value('داده فعلی باید باقی بماند'),
              ),
            );
        await db.customStatement(
          "CREATE TRIGGER fail_user_restore BEFORE INSERT ON users "
          "BEGIN SELECT RAISE(ABORT, 'forced restore failure'); END;",
        );

        final Result<void> restoreRes = await service.restoreBackup(
          backup.path,
        );
        expect(restoreRes.isFailure, isTrue);
        expect(restoreRes.failureOrNull, isA<DatabaseFailure>());
        expect(
          (await db.select(db.users).get()).single.fullName,
          'داده فعلی باید باقی بماند',
        );
        expect(await db.select(db.profiles).get(), hasLength(1));
        expect(await db.select(db.nfcCards).get(), hasLength(1));
        expect(await db.select(db.attendanceRecords).get(), hasLength(1));
        expect(await db.select(db.appSettings).get(), hasLength(7));
      },
    );

    test(
      'uses unique file names for multiple backups on the same day',
      () async {
        final BackupFileInfo first =
            (await service.createBackup()).valueOrNull!;
        final BackupFileInfo second =
            (await service.createBackup()).valueOrNull!;
        expect(first.path, isNot(second.path));
        expect(second.fileName, endsWith('.json'));
        expect((await service.listBackups()).valueOrNull, hasLength(2));
      },
    );

    test('returns false when verifying a missing file', () async {
      expect(
        (await service.verifyBackup(
          p.join(tempDir.path, 'missing.json'),
        )).valueOrNull,
        isFalse,
      );
    });

    test('restores a format-1 backup (schema 2) from a fixture', () async {
      // Device-bound values of *this* device.
      await (db.update(
        db.appSettings,
      )..where((t) => t.key.equals(SettingKeys.licenseKey))).write(
        const AppSettingsCompanion(value: Value<String>('THIS-LICENSE')),
      );
      final File fixture = File(p.join(tempDir.path, 'format1.json'))
        ..writeAsStringSync(
          File('test/fixtures/backup_format1_schema2.json').readAsStringSync(),
        );

      expect((await service.verifyBackup(fixture.path)).valueOrNull, isTrue);
      expect((await service.restoreBackup(fixture.path)).isSuccess, isTrue);

      final List<User> users = await (db.select(
        db.users,
      )..orderBy([(u) => OrderingTerm.asc(u.id)])).get();
      expect(users.map((User u) => u.id), <int>[3, 4]);
      expect(users.first.nationalCode, isNull);
      final List<AttendanceRecord> rec = await (db.select(
        db.attendanceRecords,
      )..orderBy([(r) => OrderingTerm.asc(r.id)])).get();
      expect(rec.map((AttendanceRecord r) => r.cardId), <int>[5, 6]);
      expect(rec.last.isManualEntry, isTrue);

      final Map<String, String> settings = <String, String>{
        for (final AppSetting s in await db.select(db.appSettings).get())
          s.key: s.value,
      };
      expect(settings[SettingKeys.licenseKey], 'THIS-LICENSE');
      expect(settings[SettingKeys.deviceId], isNot('OLD-DEVICE'));
      expect(settings[SettingKeys.monthlyTotalSessions], '12');
      expect(settings[SettingKeys.organizationName], 'سازمان نمونه');

      final List<MembershipPeriod> periods = await (db.select(
        db.membershipPeriods,
      )..orderBy([(m) => OrderingTerm.asc(m.userId)])).get();
      expect(periods.map((MembershipPeriod m) => m.userId), <int>[3, 4]);
      expect(periods.first.startDay, '2025-10-01');
      expect(periods.first.endDay, isNull);
      expect(periods.last.endDay, '2025-10-06');

      final List<AuditLogData> log = await db.select(db.auditLog).get();
      expect(log.last.action, 'backup.restore');
    });

    test('format-2 round trip keeps every new field and table', () async {
      await (db.update(db.users)..where((u) => u.id.equals(userId))).write(
        const UsersCompanion(
          nationalCode: Value<String?>('0012345679'),
          birthYear: Value<int?>(1392),
          size: Value<String?>('M'),
          entryYear: Value<int?>(1403),
          isSelected: Value<bool>(true),
        ),
      );
      await (db.update(
        db.profiles,
      )..where((p) => p.id.equals(profileId))).write(
        const ProfilesCompanion(
          sport: Value<String?>('فوتبال'),
          baseName: Value<String?>('پایگاه نمونه'),
          classHours: Value<String?>('۱۷ الی ۱۸:۳۰'),
          ageGroup: Value<String?>('زیر ۱۲ سال'),
        ),
      );
      await db
          .into(db.scheduleVersions)
          .insert(
            ScheduleVersionsCompanion.insert(
              profileId: profileId,
              effectiveFrom: '2026-10-23',
              weekdaysMask: 0x15,
              expectedSessions: 13,
            ),
          );
      await db
          .into(db.dayOverrides)
          .insert(
            DayOverridesCompanion.insert(
              profileId: profileId,
              day: '2026-10-28',
              type: 'closed',
              note: const Value<String?>('تعطیل رسمی'),
            ),
          );
      await db
          .into(db.membershipPeriods)
          .insert(
            MembershipPeriodsCompanion.insert(
              userId: userId,
              profileId: profileId,
              startDay: '2026-10-01',
            ),
          );
      await db
          .into(db.auditLog)
          .insert(AuditLogCompanion.insert(action: 'day.close', entity: 'day'));

      final BackupFileInfo backup = (await service.createBackup()).valueOrNull!;
      final String raw = File(backup.path).readAsStringSync();
      expect(raw, contains('"version": 2'));
      expect(raw, isNot(contains('license_key')));

      // Wipe the new data, then restore.
      await db.delete(db.dayOverrides).go();
      await db.delete(db.scheduleVersions).go();
      await (db.update(db.users)..where((u) => u.id.equals(userId))).write(
        const UsersCompanion(nationalCode: Value<String?>(null)),
      );
      expect((await service.restoreBackup(backup.path)).isSuccess, isTrue);

      final User u = await (db.select(
        db.users,
      )..where((t) => t.id.equals(userId))).getSingle();
      expect(u.nationalCode, '0012345679');
      expect(u.birthYear, 1392);
      expect(u.size, 'M');
      expect(u.entryYear, 1403);
      expect(u.isSelected, isTrue);
      final Profile prof = await (db.select(
        db.profiles,
      )..where((t) => t.id.equals(profileId))).getSingle();
      expect(prof.classHours, '۱۷ الی ۱۸:۳۰');
      expect(prof.ageGroup, 'زیر ۱۲ سال');
      expect(
        (await db.select(db.scheduleVersions).get()).single.weekdaysMask,
        0x15,
      );
      expect(
        (await db.select(db.dayOverrides).get()).single.note,
        'تعطیل رسمی',
      );
      expect(await db.select(db.membershipPeriods).get(), hasLength(1));
      final List<String> actions = (await db.select(db.auditLog).get())
          .map((AuditLogData a) => a.action)
          .toList();
      expect(
        actions,
        containsAllInOrder(<String>['day.close', 'backup.restore']),
      );
    });

    test('national code: bad check digit never blocks a backup', () async {
      await (db.update(db.users)..where((u) => u.id.equals(userId))).write(
        const UsersCompanion(nationalCode: Value<String?>('0012345678')),
      );
      final Result<BackupFileInfo> res = await service.createBackup();
      expect(res.isSuccess, isTrue);
      expect(
        (await service.verifyBackup(res.valueOrNull!.path)).valueOrNull,
        isTrue,
      );
    });

    test('national code: non-digits in a tampered file are rejected', () {
      final BackupEnvelope env = BackupEnvelope(
        applicationId: BackupFormat.applicationId,
        version: 2,
        schemaVersion: 3,
        createdAt: DateTime(2026),
        checksum: '',
        tables: BackupTables(
          profiles: <BackupProfile>[
            BackupProfile(
              id: 1,
              name: 'p',
              isActive: true,
              createdAt: DateTime(2026),
            ),
          ],
          users: <BackupUser>[
            BackupUser(
              id: 1,
              profileId: 1,
              fullName: 'n',
              ageGroup: 'a',
              sport: 's',
              isActive: true,
              createdAt: DateTime(2026),
              nationalCode: '12345abcde',
            ),
          ],
          nfcCards: const <BackupNfcCard>[],
          attendanceRecords: const <BackupAttendanceRecord>[],
          appSettings: <BackupSetting>[
            BackupSetting(
              key: SettingKeys.monthlyTotalSessions,
              value: '12',
              updatedAt: DateTime(2026),
            ),
            BackupSetting(
              key: SettingKeys.organizationName,
              value: 'o',
              updatedAt: DateTime(2026),
            ),
          ],
        ),
      );
      final BackupEnvelope signed = BackupEnvelope(
        applicationId: env.applicationId,
        version: env.version,
        schemaVersion: env.schemaVersion,
        createdAt: env.createdAt,
        checksum: calculateBackupChecksum(env.tables),
        tables: env.tables,
      );
      expect(
        () => validateBackupEnvelope(signed, schemaVersion: 3),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('rejects unknown format versions', () {
      final BackupEnvelope env = BackupEnvelope(
        applicationId: BackupFormat.applicationId,
        version: 99,
        schemaVersion: 3,
        createdAt: DateTime(2026),
        checksum: '',
        tables: const BackupTables(
          profiles: <BackupProfile>[],
          users: <BackupUser>[],
          nfcCards: <BackupNfcCard>[],
          attendanceRecords: <BackupAttendanceRecord>[],
          appSettings: <BackupSetting>[],
        ),
      );
      expect(
        () => validateBackupEnvelope(env, schemaVersion: 3),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });
}

Future<BackupEnvelope> _readEnvelope(File file) async {
  final Map<String, dynamic> json =
      jsonDecode(await file.readAsString()) as Map<String, dynamic>;
  return BackupEnvelope.fromJson(json);
}

Future<void> _writeEnvelope(File file, BackupEnvelope envelope) async {
  final String checksum = calculateBackupChecksum(envelope.tables);
  final BackupEnvelope checked = BackupEnvelope(
    applicationId: envelope.applicationId,
    version: envelope.version,
    schemaVersion: envelope.schemaVersion,
    createdAt: envelope.createdAt,
    checksum: checksum,
    tables: envelope.tables,
  );
  await file.writeAsString(jsonEncode(checked.toJson()), flush: true);
}
