import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../domain/backup_entity.dart';
import '../domain/backup_service.dart';
import 'backup_payload.dart';
import 'backup_validator.dart';

final Provider<BackupService> backupServiceProvider = Provider<BackupService>((
  ref,
) {
  return JsonBackupService(dbProvider: () => ref.read(appDatabaseProvider));
});

final class JsonBackupService implements BackupService {
  JsonBackupService({
    required AppDatabase Function() dbProvider,
    Future<Directory> Function()? documentsDirectoryProvider,
  }) : _dbProvider = dbProvider,
       _documentsDirectoryProvider =
           documentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  final AppDatabase Function() _dbProvider;
  final Future<Directory> Function() _documentsDirectoryProvider;

  Future<Directory> _backupsDir() async {
    final Directory docs = await _documentsDirectoryProvider();
    final Directory dir = Directory(p.join(docs.path, 'backups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  @override
  Future<Result<List<BackupFileInfo>>> listBackups() {
    return runGuarded(
      () async {
        final Directory dir = await _backupsDir();
        final List<FileSystemEntity> entities = await dir.list().toList();
        final List<BackupFileInfo> backups = <BackupFileInfo>[];
        for (final FileSystemEntity entity in entities) {
          if (entity is File &&
              p.extension(entity.path).toLowerCase() == '.json') {
            final FileStat stat = await entity.stat();
            backups.add(
              BackupFileInfo(
                path: entity.path,
                fileName: p.basename(entity.path),
                createdAt: stat.modified,
                sizeBytes: stat.size,
              ),
            );
          }
        }
        backups.sort(
          (BackupFileInfo a, BackupFileInfo b) =>
              b.createdAt.compareTo(a.createdAt),
        );
        return backups;
      },
      onError: (Object error, StackTrace stackTrace) => DatabaseFailure(
        'خطا در خواندن لیست فایل‌های پشتیبان.',
        cause: error,
        stackTrace: stackTrace,
      ),
    );
  }

  @override
  Future<Result<BackupFileInfo>> createBackup({String? prefix}) {
    return runGuarded(() async {
      final AppDatabase db = _dbProvider();
      final DateTime now = DateTime.now();
      final BackupTables tables = await _snapshot(db);
      final BackupEnvelope envelope = BackupEnvelope(
        applicationId: BackupFormat.applicationId,
        version: BackupFormat.version,
        schemaVersion: db.schemaVersion,
        createdAt: now,
        checksum: calculateBackupChecksum(tables),
        tables: tables,
      );
      validateBackupEnvelope(envelope, schemaVersion: db.schemaVersion);
      return _writeBackup(envelope, prefix: prefix);
    }, onError: _mapError);
  }

  @override
  Future<Result<bool>> verifyBackup(String backupPath) {
    return runGuarded(
      () async {
        final File file = File(backupPath);
        if (!await file.exists()) return false;
        try {
          final read = await _readBackupWithRaw(file);
          validateBackupEnvelope(
            read.envelope,
            schemaVersion: _dbProvider().schemaVersion,
            rawTables: read.rawTables,
          );
          return true;
        } on ValidationFailure {
          return false;
        }
      },
      onError: (Object error, StackTrace stackTrace) => DatabaseFailure(
        'خطا در بررسی سلامت فایل پشتیبان.',
        cause: error,
        stackTrace: stackTrace,
      ),
    );
  }

  @override
  Future<Result<void>> restoreBackup(String backupPath) {
    return runGuarded(() async {
      final File backupFile = File(backupPath);
      final read = await _readBackupWithRaw(backupFile);
      final BackupEnvelope envelope = read.envelope;
      final AppDatabase db = _dbProvider();
      validateBackupEnvelope(
        envelope,
        schemaVersion: db.schemaVersion,
        rawTables: read.rawTables,
      );

      final Result<BackupFileInfo> safety = await createBackup(
        prefix: 'PreRestoreSafety',
      );
      if (safety.isFailure) {
        throw safety.failureOrNull!;
      }

      await _replaceTables(db, envelope);
    }, onError: _mapError);
  }

  @override
  Future<Result<void>> shareBackup(String backupPath) {
    return runGuarded(
      () async {
        final File file = File(backupPath);
        if (!await file.exists()) {
          throw const NotFoundFailure('فایل پشتیبان یافت نشد.');
        }
        await SharePlus.instance.share(
          ShareParams(
            files: <XFile>[XFile(backupPath)],
            subject: 'نسخه پشتیبان JSON سامانه حضور و غیاب',
          ),
        );
      },
      onError: (Object error, StackTrace stackTrace) => error is Failure
          ? error
          : ExportFailure(
              'خطا در اشتراک‌گذاری فایل پشتیبان.',
              cause: error,
              stackTrace: stackTrace,
            ),
    );
  }

  Future<BackupTables> _snapshot(AppDatabase db) {
    return db.transaction(() async {
      final List<Profile> profiles = await (db.select(
        db.profiles,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      final List<User> users = await (db.select(
        db.users,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      final List<NfcCard> cards = await (db.select(
        db.nfcCards,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      final List<AttendanceRecord> attendance = await (db.select(
        db.attendanceRecords,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      final List<AppSetting> settings =
          (await (db.select(
                db.appSettings,
              )..orderBy([(t) => OrderingTerm.asc(t.key)])).get())
              .where(
                (AppSetting s) =>
                    !BackupFormat.deviceBoundSettings.contains(s.key),
              )
              .toList(growable: false);
      final List<ScheduleVersion> schedules = await (db.select(
        db.scheduleVersions,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      final List<DayOverride> overrides = await (db.select(
        db.dayOverrides,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      final List<MembershipPeriod> periods = await (db.select(
        db.membershipPeriods,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      final List<AuditLogData> audit = await (db.select(
        db.auditLog,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();

      return BackupTables(
        profiles: profiles
            .map(
              (Profile row) => BackupProfile(
                id: row.id,
                name: row.name,
                isActive: row.isActive,
                createdAt: row.createdAt,
                sport: row.sport,
                baseName: row.baseName,
                classHours: row.classHours,
                ageGroup: row.ageGroup,
              ),
            )
            .toList(growable: false),
        users: users
            .map(
              (User row) => BackupUser(
                id: row.id,
                profileId: row.profileId,
                fullName: row.fullName,
                ageGroup: row.ageGroup,
                sport: row.sport,
                isActive: row.isActive,
                createdAt: row.createdAt,
                nationalCode: row.nationalCode,
                birthYear: row.birthYear,
                size: row.size,
                entryYear: row.entryYear,
                isSelected: row.isSelected,
              ),
            )
            .toList(growable: false),
        nfcCards: cards
            .map(
              (NfcCard row) => BackupNfcCard(
                id: row.id,
                uid: row.uid,
                userId: row.userId,
                isActive: row.isActive,
                createdAt: row.createdAt,
              ),
            )
            .toList(growable: false),
        attendanceRecords: attendance
            .map(
              (AttendanceRecord row) => BackupAttendanceRecord(
                id: row.id,
                userId: row.userId,
                profileId: row.profileId,
                cardId: row.cardId,
                checkInTime: row.checkInTime,
                dateOnly: row.dateOnly,
                isManualEntry: row.isManualEntry,
                note: row.note,
              ),
            )
            .toList(growable: false),
        appSettings: settings
            .map(
              (AppSetting row) => BackupSetting(
                key: row.key,
                value: row.value,
                updatedAt: row.updatedAt,
              ),
            )
            .toList(growable: false),
        scheduleVersions: schedules
            .map(
              (ScheduleVersion r) => BackupScheduleVersion(
                id: r.id,
                profileId: r.profileId,
                effectiveFrom: r.effectiveFrom,
                weekdaysMask: r.weekdaysMask,
                expectedSessions: r.expectedSessions,
                createdAt: r.createdAt,
              ),
            )
            .toList(growable: false),
        dayOverrides: overrides
            .map(
              (DayOverride r) => BackupDayOverride(
                id: r.id,
                profileId: r.profileId,
                day: r.day,
                type: r.type,
                note: r.note,
                createdAt: r.createdAt,
              ),
            )
            .toList(growable: false),
        membershipPeriods: periods
            .map(
              (MembershipPeriod r) => BackupMembershipPeriod(
                id: r.id,
                userId: r.userId,
                profileId: r.profileId,
                startDay: r.startDay,
                endDay: r.endDay,
              ),
            )
            .toList(growable: false),
        auditLog: audit
            .map(
              (AuditLogData r) => BackupAuditEntry(
                id: r.id,
                at: r.at,
                action: r.action,
                profileId: r.profileId,
                entity: r.entity,
                entityId: r.entityId,
                before: r.before,
                after: r.after,
              ),
            )
            .toList(growable: false),
      );
    });
  }

  /// Replaces all data with the backup in one transaction. Device-bound
  /// settings (license, device id) are kept from this device. A format-1
  /// backup gets membership periods backfilled exactly like the v3
  /// migration does.
  Future<void> _replaceTables(AppDatabase db, BackupEnvelope envelope) {
    final BackupTables tables = envelope.tables;
    return db.transaction(() async {
      final List<AppSetting> deviceSettings = await (db.select(
        db.appSettings,
      )..where((t) => t.key.isIn(BackupFormat.deviceBoundSettings))).get();

      await db.delete(db.auditLog).go();
      await db.delete(db.membershipPeriods).go();
      await db.delete(db.dayOverrides).go();
      await db.delete(db.scheduleVersions).go();
      await db.delete(db.attendanceRecords).go();
      await db.delete(db.nfcCards).go();
      await db.delete(db.users).go();
      await db.delete(db.profiles).go();
      await db.delete(db.appSettings).go();

      if (tables.profiles.isNotEmpty) {
        await db.batch((Batch batch) {
          batch.insertAll(
            db.profiles,
            tables.profiles
                .map(
                  (BackupProfile row) => ProfilesCompanion(
                    id: Value(row.id),
                    name: Value(row.name),
                    isActive: Value(row.isActive),
                    createdAt: Value(row.createdAt),
                    sport: Value(row.sport),
                    baseName: Value(row.baseName),
                    classHours: Value(row.classHours),
                    ageGroup: Value(row.ageGroup),
                  ),
                )
                .toList(growable: false),
          );
        });
      }
      if (tables.users.isNotEmpty) {
        await db.batch((Batch batch) {
          batch.insertAll(
            db.users,
            tables.users
                .map(
                  (BackupUser row) => UsersCompanion(
                    id: Value(row.id),
                    profileId: Value(row.profileId),
                    fullName: Value(row.fullName),
                    ageGroup: Value(row.ageGroup),
                    sport: Value(row.sport),
                    isActive: Value(row.isActive),
                    createdAt: Value(row.createdAt),
                    nationalCode: Value(row.nationalCode),
                    birthYear: Value(row.birthYear),
                    size: Value(row.size),
                    entryYear: Value(row.entryYear),
                    isSelected: Value(row.isSelected),
                  ),
                )
                .toList(growable: false),
          );
        });
      }
      if (tables.nfcCards.isNotEmpty) {
        await db.batch((Batch batch) {
          batch.insertAll(
            db.nfcCards,
            tables.nfcCards
                .map(
                  (BackupNfcCard row) => NfcCardsCompanion(
                    id: Value(row.id),
                    uid: Value(row.uid),
                    userId: Value(row.userId),
                    isActive: Value(row.isActive),
                    createdAt: Value(row.createdAt),
                  ),
                )
                .toList(growable: false),
          );
        });
      }
      if (tables.attendanceRecords.isNotEmpty) {
        await db.batch((Batch batch) {
          batch.insertAll(
            db.attendanceRecords,
            tables.attendanceRecords
                .map(
                  (BackupAttendanceRecord row) => AttendanceRecordsCompanion(
                    id: Value(row.id),
                    userId: Value(row.userId),
                    profileId: Value(row.profileId),
                    cardId: Value(row.cardId),
                    checkInTime: Value(row.checkInTime),
                    dateOnly: Value(row.dateOnly),
                    isManualEntry: Value(row.isManualEntry),
                    note: Value(row.note),
                  ),
                )
                .toList(growable: false),
          );
        });
      }
      if (tables.appSettings.isNotEmpty) {
        await db.batch((Batch batch) {
          batch.insertAll(
            db.appSettings,
            tables.appSettings
                .map(
                  (BackupSetting row) => AppSettingsCompanion(
                    key: Value(row.key),
                    value: Value(row.value),
                    updatedAt: Value(row.updatedAt),
                  ),
                )
                .where(
                  (AppSettingsCompanion c) =>
                      !BackupFormat.deviceBoundSettings.contains(c.key.value),
                )
                .toList(growable: false),
          );
        });
      }
      await db.batch((Batch batch) {
        batch.insertAll(
          db.appSettings,
          deviceSettings
              .map((AppSetting s) => s.toCompanion(true))
              .toList(growable: false),
          mode: InsertMode.insertOrReplace,
        );
        batch.insertAll(
          db.scheduleVersions,
          tables.scheduleVersions
              .map(
                (BackupScheduleVersion r) => ScheduleVersionsCompanion.insert(
                  id: Value(r.id),
                  profileId: r.profileId,
                  effectiveFrom: r.effectiveFrom,
                  weekdaysMask: r.weekdaysMask,
                  expectedSessions: r.expectedSessions,
                  createdAt: Value(r.createdAt),
                ),
              )
              .toList(growable: false),
        );
        batch.insertAll(
          db.dayOverrides,
          tables.dayOverrides
              .map(
                (BackupDayOverride r) => DayOverridesCompanion.insert(
                  id: Value(r.id),
                  profileId: r.profileId,
                  day: r.day,
                  type: r.type,
                  note: Value(r.note),
                  createdAt: Value(r.createdAt),
                ),
              )
              .toList(growable: false),
        );
        batch.insertAll(
          db.membershipPeriods,
          tables.membershipPeriods
              .map(
                (BackupMembershipPeriod r) => MembershipPeriodsCompanion.insert(
                  id: Value(r.id),
                  userId: r.userId,
                  profileId: r.profileId,
                  startDay: r.startDay,
                  endDay: Value(r.endDay),
                ),
              )
              .toList(growable: false),
        );
        batch.insertAll(
          db.auditLog,
          tables.auditLog
              .map(
                (BackupAuditEntry r) => AuditLogCompanion.insert(
                  id: Value(r.id),
                  at: Value(r.at),
                  action: r.action,
                  profileId: Value(r.profileId),
                  entity: r.entity,
                  entityId: Value(r.entityId),
                  before: Value(r.before),
                  after: Value(r.after),
                ),
              )
              .toList(growable: false),
        );
      });
      // Device-bound settings always exist, even if this device had none.
      await db.batch((Batch b) {
        b.insertAll(db.appSettings, <AppSettingsCompanion>[
          for (final String key in <String>[
            SettingKeys.licenseKey,
            SettingKeys.licenseExpiryDate,
            SettingKeys.deviceId,
          ])
            AppSettingsCompanion.insert(key: key, value: ''),
        ], mode: InsertMode.insertOrIgnore);
      });
      await db.backfillMissingMembership();
      await db
          .into(db.auditLog)
          .insert(
            AuditLogCompanion.insert(
              action: 'backup.restore',
              entity: 'database',
              before: Value<String>(
                '{"formatVersion":${envelope.version},'
                '"schemaVersion":${envelope.schemaVersion}}',
              ),
            ),
          );
    });
  }

  Future<BackupFileInfo> _writeBackup(
    BackupEnvelope envelope, {
    String? prefix,
  }) async {
    final String safePrefix = prefix ?? 'Backup';
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(safePrefix)) {
      throw const ValidationFailure(<String, String>{
        'backup': 'نام فایل پشتیبان معتبر نیست.',
      });
    }

    final Directory dir = await _backupsDir();
    final DateTime now = envelope.createdAt;
    final String date =
        '${now.year.toString().padLeft(4, '0')}_'
        '${now.month.toString().padLeft(2, '0')}_'
        '${now.day.toString().padLeft(2, '0')}';
    final String time =
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';
    final String base = '${safePrefix}_$date';
    String destPath = p.join(dir.path, '$base.json');
    int collision = 0;
    while (await File(destPath).exists()) {
      collision++;
      destPath = p.join(
        dir.path,
        collision == 1
            ? '${base}_$time.json'
            : '${base}_${time}_$collision.json',
      );
    }

    final File dest = File(destPath);
    final File temp = File('$destPath.tmp');
    try {
      final String encoded = const JsonEncoder.withIndent(
        '  ',
      ).convert(envelope.toJson());
      await temp.writeAsString(encoded, flush: true);
      await temp.rename(dest.path);
      await _readBackup(dest);
      final FileStat stat = await dest.stat();
      return BackupFileInfo(
        path: dest.path,
        fileName: p.basename(dest.path),
        createdAt: stat.modified,
        sizeBytes: stat.size,
      );
    } catch (_) {
      if (await temp.exists()) await temp.delete();
      if (await dest.exists()) await dest.delete();
      rethrow;
    }
  }

  Future<BackupEnvelope> _readBackup(File file) async =>
      (await _readBackupWithRaw(file)).envelope;

  Future<({BackupEnvelope envelope, Object? rawTables})> _readBackupWithRaw(
    File file,
  ) async {
    if (!await file.exists()) {
      throw const NotFoundFailure('فایل پشتیبان انتخاب‌شده وجود ندارد.');
    }
    if (await file.length() > BackupFormat.maxFileBytes) {
      throw const ValidationFailure(<String, String>{
        'backup': 'حجم فایل پشتیبان بیش از حد مجاز است.',
      });
    }

    final Object? decoded;
    try {
      final List<int> bytes = await file.readAsBytes();
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const ValidationFailure(<String, String>{
        'backup': 'فایل پشتیبان JSON معتبر نیست.',
      });
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ValidationFailure(<String, String>{
        'backup': 'ساختار فایل پشتیبان معتبر نیست.',
      });
    }

    final BackupEnvelope envelope;
    try {
      envelope = BackupEnvelope.fromJson(decoded);
    } on CheckedFromJsonException {
      throw const ValidationFailure(<String, String>{
        'backup': 'ساختار یا نوع داده‌های فایل پشتیبان معتبر نیست.',
      });
    }
    return (envelope: envelope, rawTables: decoded['tables']);
  }

  Failure _mapError(Object error, StackTrace stackTrace) {
    if (error is Failure) return error;
    return DatabaseFailure(
      'عملیات پشتیبان‌گیری یا بازیابی انجام نشد.',
      cause: error,
      stackTrace: stackTrace,
    );
  }
}
