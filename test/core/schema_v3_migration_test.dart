import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Schema v2 → v3 from a fixture produced by the real v2 Drift code
/// (test/fixtures/schema_v2.sql). All data is synthetic.
void main() {
  final String v2Schema = File(
    'test/fixtures/schema_v2.sql',
  ).readAsStringSync();

  // Local-time epoch seconds so day keys do not depend on the test machine.
  int t(int y, int m, int d, [int h = 12]) =>
      DateTime(y, m, d, h).millisecondsSinceEpoch ~/ 1000;

  void seedV2(sqlite.Database db) {
    db.execute(v2Schema);
    db
      ..execute('''
        INSERT INTO profiles (id, name, is_active, created_at) VALUES
          (1, 'پروفایل اصلی', 1, ${t(2025, 9, 1)}),
          (2, 'پایگاه نمونه', 1, ${t(2025, 9, 2)});
      ''')
      ..execute('''
        INSERT INTO users (id, profile_id, full_name, age_group, sport, is_active, created_at) VALUES
          (10, 1, 'نمونه فعال قدیمی', 'زیر ۱۲ سال', 'فوتبال', 1, ${t(2025, 10, 10)}),
          (11, 1, 'نمونه غیرفعال', 'زیر ۱۲ سال', 'فوتبال', 0, ${t(2025, 10, 1)}),
          (12, 2, 'نمونه بدون حضور', 'زیر ۱۴ سال', 'فوتبال', 1, ${t(2025, 11, 1)}),
          (13, 2, 'نمونه غیرفعال بی‌حضور', 'زیر ۱۴ سال', 'فوتبال', 0, ${t(2025, 11, 2)});
      ''')
      ..execute('''
        INSERT INTO nfc_cards (id, uid, user_id, is_active, created_at) VALUES
          (20, '0A1B2C3D', 10, 1, ${t(2025, 10, 10)}),
          (21, '0A1B2C3E', 11, 0, ${t(2025, 10, 1)});
      ''')
      ..execute('''
        INSERT INTO attendance_records
          (id, user_id, profile_id, card_id, check_in_time, date_only, is_manual_entry) VALUES
          (30, 10, 1, 20, ${t(2025, 10, 4, 17)}, '2025-10-04', 0),
          (31, 10, 1, 20, ${t(2025, 10, 20, 17)}, '2025-10-20', 1),
          (32, 11, 1, 21, ${t(2025, 10, 6, 17)}, '2025-10-06', 0),
          (33, 11, 1, 21, ${t(2025, 10, 13, 17)}, '2025-10-13', 0);
      ''')
      ..execute('''
        INSERT INTO app_settings (key, value, updated_at) VALUES
          ('monthly_total_sessions', '12', 0),
          ('organization_name', 'سازمان نمونه', 0),
          ('license_key', 'LIC', 0),
          ('license_expiry_date', '', 0),
          ('device_id', 'DEV', 0),
          ('active_profile_id', '2', 0);
      ''')
      ..execute('PRAGMA user_version = 2;');
  }

  Future<AppDatabase> openMigrated() async {
    final AppDatabase db = AppDatabase.forTesting(
      NativeDatabase.memory(setup: seedV2),
    );
    await db.customSelect('SELECT 1').get(); // run migrations
    return db;
  }

  Future<Map<String, List<String>>> columns(AppDatabase db) async {
    final List<QueryRow> tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%' ORDER BY name",
        )
        .get();
    final Map<String, List<String>> out = <String, List<String>>{};
    for (final QueryRow r in tables) {
      final String name = r.read<String>('name');
      out[name] =
          (await db.customSelect('PRAGMA table_info("$name")').get())
              .map(
                (QueryRow c) =>
                    '${c.read<String>('name')}:${c.read<String>('type')}:'
                    '${c.read<int>('notnull')}',
              )
              .toList()
            ..sort();
    }
    return out;
  }

  test('fixture is a genuine v2 schema', () {
    expect(v2Schema, contains('"card_id" INTEGER NOT NULL'));
    expect(v2Schema, isNot(contains('national_code')));
  });

  test('every v2 row survives unchanged', () async {
    final AppDatabase db = await openMigrated();
    addTearDown(db.close);

    expect(
      (await db.select(db.profiles).get()).map((Profile p) => p.name),
      <String>['پروفایل اصلی', 'پایگاه نمونه'],
    );
    final List<User> users = await (db.select(
      db.users,
    )..orderBy([(u) => OrderingTerm.asc(u.id)])).get();
    expect(users.map((User u) => u.id), <int>[10, 11, 12, 13]);
    expect(users.map((User u) => u.fullName).first, 'نمونه فعال قدیمی');
    expect(users.map((User u) => u.isActive), <bool>[true, false, true, false]);
    for (final User u in users) {
      expect(u.nationalCode, isNull);
      expect(u.birthYear, isNull);
      expect(u.size, isNull);
      expect(u.isSelected, isFalse);
    }

    final List<NfcCard> cards = await db.select(db.nfcCards).get();
    expect(cards.map((NfcCard c) => c.uid), <String>['0A1B2C3D', '0A1B2C3E']);

    final List<AttendanceRecord> rec = await (db.select(
      db.attendanceRecords,
    )..orderBy([(r) => OrderingTerm.asc(r.id)])).get();
    expect(rec.map((AttendanceRecord r) => r.id), <int>[30, 31, 32, 33]);
    expect(rec.map((AttendanceRecord r) => r.cardId), <int>[20, 20, 21, 21]);
    expect(rec.map((AttendanceRecord r) => r.dateOnly), <String>[
      '2025-10-04',
      '2025-10-20',
      '2025-10-06',
      '2025-10-13',
    ]);
    expect(rec[1].isManualEntry, isTrue);
    expect(rec[0].checkInTime, DateTime(2025, 10, 4, 17));
    expect(rec.every((AttendanceRecord r) => r.note == null), isTrue);

    final Map<String, String> settings = <String, String>{
      for (final AppSetting s in await db.select(db.appSettings).get())
        s.key: s.value,
    };
    expect(settings['monthly_total_sessions'], '12');
    expect(settings['license_key'], 'LIC');
    expect(settings['device_id'], 'DEV');
    expect(settings['active_profile_id'], '2');
  });

  test('membership periods and entry year are backfilled', () async {
    final AppDatabase db = await openMigrated();
    addTearDown(db.close);

    final Map<int, MembershipPeriod> byUser = <int, MembershipPeriod>{
      for (final MembershipPeriod m
          in await db.select(db.membershipPeriods).get())
        m.userId: m,
    };
    expect(byUser.length, 4);
    // Tapped before registration: start at the first tap; still open.
    expect(byUser[10]!.startDay, '2025-10-04');
    expect(byUser[10]!.endDay, isNull);
    // Inactive: closed at the last tap.
    expect(byUser[11]!.startDay, '2025-10-01');
    expect(byUser[11]!.endDay, '2025-10-13');
    // No taps.
    expect(byUser[12]!.startDay, '2025-11-01');
    expect(byUser[12]!.endDay, isNull);
    expect(byUser[13]!.startDay, '2025-11-02');
    expect(byUser[13]!.endDay, '2025-11-02');
    expect(byUser[12]!.profileId, 2);

    final List<User> users = await db.select(db.users).get();
    // 2025-10-04 and 2025-11-01 are both in Jalali 1404.
    expect(users.map((User u) => u.entryYear).toSet(), <int>{1404});

    // Running the backfill again adds nothing.
    await db.backfillMissingMembership();
    expect(await db.select(db.membershipPeriods).get(), hasLength(4));
  });

  test('schema matches a fresh v3 install exactly', () async {
    final AppDatabase migrated = await openMigrated();
    final AppDatabase fresh = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(migrated.close);
    addTearDown(fresh.close);
    await fresh.customSelect('SELECT 1').get();

    expect(await columns(migrated), await columns(fresh));
    final int version =
        (await migrated.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version');
    expect(version, 3);
    expect(
      await migrated.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );
    expect(
      (await migrated.customSelect('PRAGMA integrity_check').getSingle())
          .read<String>('integrity_check'),
      'ok',
    );

    final Set<String> indexes =
        (await migrated
                .customSelect(
                  "SELECT name FROM sqlite_master WHERE type='index'",
                )
                .get())
            .map((QueryRow r) => r.read<String>('name'))
            .toSet();
    expect(
      indexes,
      containsAll(<String>[
        'idx_attendance_date_only',
        'idx_attendance_profile_date',
        'idx_users_profile_active_name',
        'idx_schedule_profile_from',
        'idx_membership_user',
        'idx_audit_at',
      ]),
    );
  });

  test('migration is logged in the audit log', () async {
    final AppDatabase db = await openMigrated();
    addTearDown(db.close);
    final List<AuditLogData> log = await db.select(db.auditLog).get();
    expect(log, hasLength(1));
    expect(log.single.action, 'schema.migrate');
    expect(log.single.before, '{"schemaVersion":2}');
  });

  test('deleting a card keeps attendance history (blocker D1)', () async {
    final AppDatabase db = await openMigrated();
    addTearDown(db.close);
    await (db.delete(db.nfcCards)..where((c) => c.id.equals(21))).go();
    final List<AttendanceRecord> rec = await (db.select(
      db.attendanceRecords,
    )..where((r) => r.userId.equals(11))).get();
    expect(rec, hasLength(2));
    expect(rec.every((AttendanceRecord r) => r.cardId == null), isTrue);
  });

  test('manual entry without a card is allowed; one per day still', () async {
    final AppDatabase db = await openMigrated();
    addTearDown(db.close);
    await db
        .into(db.attendanceRecords)
        .insert(
          AttendanceRecordsCompanion.insert(
            userId: 12,
            profileId: 2,
            checkInTime: DateTime(2025, 11, 3, 17),
            dateOnly: '2025-11-03',
            isManualEntry: const Value<bool>(true),
            note: const Value<String>('ثبت دستی'),
          ),
        );
    await expectLater(
      db
          .into(db.attendanceRecords)
          .insert(
            AttendanceRecordsCompanion.insert(
              userId: 12,
              profileId: 2,
              checkInTime: DateTime(2025, 11, 3, 18),
              dateOnly: '2025-11-03',
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('new tables enforce their constraints', () async {
    final AppDatabase db = await openMigrated();
    addTearDown(db.close);

    await db
        .into(db.dayOverrides)
        .insert(
          DayOverridesCompanion.insert(
            profileId: 1,
            day: '2025-10-04',
            type: 'closed',
          ),
        );
    await expectLater(
      db
          .into(db.dayOverrides)
          .insert(
            DayOverridesCompanion.insert(
              profileId: 1,
              day: '2025-10-04',
              type: 'extra',
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      db.customStatement(
        "INSERT INTO day_overrides (profile_id, day, type) VALUES (1, '2025-10-05', 'bogus')",
      ),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      db.customStatement(
        "INSERT INTO schedule_versions (profile_id, effective_from, weekdays_mask, expected_sessions) "
        "VALUES (1, '2025-10-01', 128, 12)",
      ),
      throwsA(isA<SqliteException>()),
    );
    await db
        .into(db.scheduleVersions)
        .insert(
          ScheduleVersionsCompanion.insert(
            profileId: 1,
            effectiveFrom: '2025-10-01',
            weekdaysMask: 0x15,
            expectedSessions: 13,
          ),
        );
    // Deleting a profile cascades to its schedule and overrides.
    await db.customStatement('PRAGMA foreign_keys = ON');
    await (db.delete(db.profiles)..where((p) => p.id.equals(1))).go();
    expect(await db.select(db.scheduleVersions).get(), isEmpty);
    expect(await db.select(db.dayOverrides).get(), isEmpty);
  });
}
