import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../features/attendance/domain/rules/day_key.dart';
import '../constants/app_constants.dart';
import 'tables/app_settings_table.dart';
import 'tables/attendance_records_table.dart';
import 'tables/audit_log_table.dart';
import 'tables/day_overrides_table.dart';
import 'tables/membership_periods_table.dart';
import 'tables/nfc_cards_table.dart';
import 'tables/profiles_table.dart';
import 'tables/schedule_versions_table.dart';
import 'tables/users_table.dart';

part 'app_database.g.dart';

/// Well-known keys stored in [AppSettings].
abstract final class SettingKeys {
  static const String monthlyTotalSessions = 'monthly_total_sessions';
  static const String organizationName = 'organization_name';
  static const String licenseKey = 'license_key';
  static const String licenseExpiryDate = 'license_expiry_date';
  static const String deviceId = 'device_id';
  static const String activeProfileId = 'active_profile_id';
}

/// Central type-safe SQLite database powered by Drift.
///
/// Use the default constructor in production and [AppDatabase.forTesting] in
/// unit/integration tests with an in-memory [QueryExecutor].
@DriftDatabase(
  tables: [
    Profiles,
    Users,
    NfcCards,
    AttendanceRecords,
    AppSettings,
    ScheduleVersions,
    DayOverrides,
    MembershipPeriods,
    AuditLog,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _ensureDefaultProfile();
      await _seedDefaultSettings();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await _upgradeFromV1(m);
      }
      if (from < 3) {
        await _upgradeFromV2(m, from);
      }
      await _seedDefaultSettings();
    },
    beforeOpen: (OpeningDetails details) async {
      // Enforce referential integrity on every connection.
      await customStatement('PRAGMA foreign_keys = ON;');
      // Improve concurrent read/write resilience and crash safety.
      await customStatement('PRAGMA journal_mode = WAL;');
    },
  );

  Future<void> _upgradeFromV1(Migrator m) async {
    await m.createTable(profiles);
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_profiles_active_name '
      'ON profiles (is_active, name);',
    );
    final int defaultProfileId = await _ensureDefaultProfile();

    // The table definitions are the current (v3) ones, so the v3 columns
    // are created here too; the v3 step then skips columns that exist.
    await m.alterTable(
      TableMigration(
        users,
        newColumns: [
          users.profileId,
          users.nationalCode,
          users.birthYear,
          users.size,
          users.entryYear,
          users.isSelected,
        ],
        columnTransformer: {users.profileId: Constant<int>(defaultProfileId)},
      ),
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_users_profile_active_name '
      'ON users (profile_id, is_active, full_name);',
    );

    await m.alterTable(
      TableMigration(
        attendanceRecords,
        newColumns: [
          attendanceRecords.profileId,
          attendanceRecords.isManualEntry,
          attendanceRecords.note,
        ],
        columnTransformer: {
          attendanceRecords.profileId: Constant<int>(defaultProfileId),
          attendanceRecords.isManualEntry: const Constant<bool>(false),
        },
      ),
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_attendance_profile_date '
      'ON attendance_records (profile_id, date_only);',
    );
  }

  /// v2 → v3. Additive only: no existing row is deleted or rewritten except
  /// the rebuild of `attendance_records`, which copies every row unchanged.
  Future<void> _upgradeFromV2(Migrator m, int from) async {
    // Users: optional fields for the monthly form.
    for (final GeneratedColumn<Object> c in <GeneratedColumn<Object>>[
      users.nationalCode,
      users.birthYear,
      users.size,
      users.entryYear,
      users.isSelected,
    ]) {
      await _addColumnIfMissing(m, users, c);
    }

    // Profiles: optional form header.
    for (final GeneratedColumn<Object> c in <GeneratedColumn<Object>>[
      profiles.sport,
      profiles.baseName,
      profiles.classHours,
      profiles.ageGroup,
    ]) {
      await _addColumnIfMissing(m, profiles, c);
    }

    // Attendance: card_id becomes nullable with ON DELETE SET NULL (manual
    // entries, and deleting a card no longer deletes history); add `note`.
    // The rebuild copies every row with its id unchanged.
    final bool hasNote = await _hasColumn('attendance_records', 'note');
    await m.alterTable(
      TableMigration(
        attendanceRecords,
        newColumns: hasNote ? const [] : [attendanceRecords.note],
      ),
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_attendance_date_only '
      'ON attendance_records (date_only);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_attendance_profile_date '
      'ON attendance_records (profile_id, date_only);',
    );

    await m.createTable(scheduleVersions);
    await m.createTable(dayOverrides);
    await m.createTable(membershipPeriods);
    await m.createTable(auditLog);
    await m.createIndex(idxScheduleProfileFrom);
    await m.createIndex(idxMembershipUser);
    await m.createIndex(idxAuditAt);

    await backfillMissingMembership();

    await into(auditLog).insert(
      AuditLogCompanion.insert(
        action: 'schema.migrate',
        entity: 'database',
        before: Value<String>('{"schemaVersion":$from}'),
        after: const Value<String>('{"schemaVersion":3}'),
      ),
    );
  }

  Future<bool> _hasColumn(String table, String column) async {
    final List<QueryRow> rows = await customSelect(
      'PRAGMA table_info($table);',
    ).get();
    return rows.any((QueryRow r) => r.read<String>('name') == column);
  }

  Future<void> _addColumnIfMissing(
    Migrator m,
    TableInfo<Table, dynamic> table,
    GeneratedColumn<Object> column,
  ) async {
    if (!await _hasColumn(table.actualTableName, column.name)) {
      await m.addColumn(table, column);
    }
  }

  /// Gives every user that has no membership period exactly one:
  /// start = earliest of registration day and first attendance day;
  /// end = open for active users, last attendance day (or start) for
  /// inactive ones. Entry year = Jalali year of start.
  ///
  /// Used by the v2→v3 migration and when restoring a format-1 backup.
  /// Users that already have a period are left untouched, so it is safe to
  /// run more than once.
  Future<void> backfillMissingMembership() async {
    final List<User> all = await customSelect(
      'SELECT * FROM users u WHERE NOT EXISTS '
      '(SELECT 1 FROM membership_periods m WHERE m.user_id = u.id) '
      'ORDER BY u.id',
      readsFrom: <ResultSetImplementation<HasResultSet, dynamic>>{
        users,
        membershipPeriods,
      },
    ).asyncMap((QueryRow row) => users.mapFromRow(row)).get();
    for (final User u in all) {
      final QueryRow span = await customSelect(
        'SELECT MIN(date_only) AS first_day, MAX(date_only) AS last_day '
        'FROM attendance_records WHERE user_id = ?',
        variables: <Variable<Object>>[Variable<int>(u.id)],
      ).getSingle();
      final DayKey created = DayKey.fromDateTime(u.createdAt);
      final DayKey? firstTap = DayKey.tryParse(
        span.readNullable<String>('first_day') ?? '',
      );
      final DayKey? lastTap = DayKey.tryParse(
        span.readNullable<String>('last_day') ?? '',
      );
      final DayKey start = firstTap != null && firstTap.isBefore(created)
          ? firstTap
          : created;
      DayKey? end;
      if (!u.isActive) {
        end = lastTap != null && lastTap.isAfter(start) ? lastTap : start;
      }
      await into(membershipPeriods).insert(
        MembershipPeriodsCompanion.insert(
          userId: u.id,
          profileId: u.profileId,
          startDay: start.key,
          endDay: Value<String?>(end?.key),
        ),
      );
      if (u.entryYear == null) {
        await (update(
          users,
        )..where(($UsersTable t) => t.id.equals(u.id))).write(
          UsersCompanion(entryYear: Value<int?>(start.toJalali().year)),
        );
      }
    }
  }

  Future<int> _ensureDefaultProfile() async {
    final Profile? existing =
        await (select(profiles)
              ..where(($ProfilesTable p) => p.isActive.equals(true))
              ..orderBy([($ProfilesTable p) => OrderingTerm.asc(p.id)])
              ..limit(1))
            .getSingleOrNull();
    if (existing != null) {
      return existing.id;
    }

    return into(
      profiles,
    ).insert(ProfilesCompanion.insert(name: 'پروفایل اصلی'));
  }

  Future<void> _seedDefaultSettings() async {
    await batch((Batch b) {
      b.insertAll(appSettings, [
        AppSettingsCompanion.insert(
          key: SettingKeys.monthlyTotalSessions,
          value: '26',
        ),
        AppSettingsCompanion.insert(
          key: SettingKeys.organizationName,
          value: AppConstants.organizationName,
        ),
        AppSettingsCompanion.insert(key: SettingKeys.licenseKey, value: ''),
        AppSettingsCompanion.insert(
          key: SettingKeys.licenseExpiryDate,
          value: '',
        ),
        AppSettingsCompanion.insert(key: SettingKeys.deviceId, value: ''),
        AppSettingsCompanion.insert(
          key: SettingKeys.activeProfileId,
          value: '',
        ),
      ], mode: InsertMode.insertOrIgnore);
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final Directory dir = await getApplicationDocumentsDirectory();
    final File file = File(p.join(dir.path, AppConstants.databaseFileName));
    return NativeDatabase.createInBackground(file);
  });
}
