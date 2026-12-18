import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';

void main() {
  test(
    'creates schema version 3 with a default profile and license settings',
    () async {
      final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final List<Profile> profiles = await db.select(db.profiles).get();
      expect(profiles, hasLength(1));
      expect(profiles.single.name, 'پروفایل اصلی');
      expect(profiles.single.isActive, isTrue);

      final Set<String> settingKeys = (await db.select(db.appSettings).get())
          .map((AppSetting s) => s.key)
          .toSet();
      expect(
        settingKeys,
        containsAll(<String>[
          SettingKeys.monthlyTotalSessions,
          SettingKeys.organizationName,
          SettingKeys.licenseKey,
          SettingKeys.licenseExpiryDate,
          SettingKeys.deviceId,
          SettingKeys.activeProfileId,
        ]),
      );
    },
  );

  test('migrates version 1 data without losing users, cards, or attendance', () async {
    final AppDatabase db = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (database) {
          database
            ..execute('''
              CREATE TABLE users (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                full_name TEXT NOT NULL,
                age_group TEXT NOT NULL,
                sport TEXT NOT NULL,
                phone_number TEXT NULL,
                is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
                created_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
              );
            ''')
            ..execute('''
              CREATE TABLE nfc_cards (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                uid TEXT NOT NULL UNIQUE,
                user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
                is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
                created_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
              );
            ''')
            ..execute('''
              CREATE TABLE attendance_records (
                id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
                card_id INTEGER NOT NULL REFERENCES nfc_cards (id) ON DELETE CASCADE,
                check_in_time INTEGER NOT NULL,
                date_only TEXT NOT NULL,
                UNIQUE (user_id, date_only)
              );
            ''')
            ..execute('''
              CREATE TABLE app_settings (
                key TEXT NOT NULL PRIMARY KEY,
                value TEXT NOT NULL,
                updated_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
              );
            ''')
            ..execute(
              'CREATE INDEX idx_users_active_name ON users (is_active, full_name)',
            )
            ..execute(
              'CREATE INDEX idx_nfc_cards_user ON nfc_cards (user_id, is_active)',
            )
            ..execute(
              'CREATE INDEX idx_attendance_date_only ON attendance_records (date_only)',
            )
            ..execute('''
              INSERT INTO users
                (id, full_name, age_group, sport, phone_number, is_active, created_at)
              VALUES
                (7, 'کاربر نسخه یک', 'جوان', 'فوتبال', '09120000000', 1, 1764000000);
            ''')
            ..execute('''
              INSERT INTO nfc_cards (id, uid, user_id, is_active, created_at)
              VALUES (11, 'AABBCCDD', 7, 1, 1764000000);
            ''')
            ..execute('''
              INSERT INTO attendance_records
                (id, user_id, card_id, check_in_time, date_only)
              VALUES
                (13, 7, 11, 1764003600, '2025-11-25');
            ''')
            ..execute('''
              INSERT INTO app_settings (key, value, updated_at) VALUES
                ('monthly_total_sessions', '12', 1764000000),
                ('organization_name', 'سازمان قبلی', 1764000000);
            ''')
            ..execute('PRAGMA foreign_keys = ON;')
            ..execute('PRAGMA user_version = 1;');
        },
      ),
    );
    addTearDown(db.close);

    final Profile profile = (await db.select(db.profiles).get()).single;
    final User user = (await db.select(db.users).get()).single;
    final NfcCard card = (await db.select(db.nfcCards).get()).single;
    final AttendanceRecord attendance =
        (await db.select(db.attendanceRecords).get()).single;

    expect(user.id, 7);
    expect(user.fullName, 'کاربر نسخه یک');
    expect(user.ageGroup, 'جوان');
    expect(user.sport, 'فوتبال');
    expect(user.profileId, profile.id);
    expect(card.id, 11);
    expect(card.uid, 'AABBCCDD');
    expect(card.userId, user.id);
    expect(attendance.id, 13);
    expect(attendance.userId, user.id);
    expect(attendance.cardId, card.id);
    expect(attendance.profileId, profile.id);
    expect(attendance.dateOnly, '2025-11-25');
    expect(attendance.isManualEntry, isFalse);
    expect(
      attendance.checkInTime,
      DateTime.fromMillisecondsSinceEpoch(1764003600 * 1000),
    );

    final List<String> userColumns =
        (await db.customSelect('PRAGMA table_info(users);').get())
            .map((QueryRow row) => row.read<String>('name'))
            .toList(growable: false);
    expect(userColumns, contains('profile_id'));
    expect(userColumns, isNot(contains('phone_number')));

    final Map<String, String> settings = <String, String>{
      for (final AppSetting setting in await db.select(db.appSettings).get())
        setting.key: setting.value,
    };
    expect(settings[SettingKeys.monthlyTotalSessions], '12');
    expect(settings[SettingKeys.organizationName], 'سازمان قبلی');
    expect(settings, contains(SettingKeys.licenseKey));
    expect(settings, contains(SettingKeys.licenseExpiryDate));
    expect(settings, contains(SettingKeys.deviceId));

    final int secondProfileId = await db
        .into(db.profiles)
        .insert(ProfilesCompanion.insert(name: 'پروفایل دوم'));
    await db
        .into(db.attendanceRecords)
        .insert(
          AttendanceRecordsCompanion.insert(
            userId: user.id,
            profileId: secondProfileId,
            cardId: Value(card.id),
            checkInTime: DateTime(2025, 11, 25, 12),
            dateOnly: '2025-11-25',
          ),
        );
    await expectLater(
      db
          .into(db.attendanceRecords)
          .insert(
            AttendanceRecordsCompanion.insert(
              userId: user.id,
              profileId: secondProfileId,
              cardId: Value(card.id),
              checkInTime: DateTime(2025, 11, 25, 13),
              dateOnly: '2025-11-25',
            ),
          ),
      throwsA(anything),
    );

    final Set<String> indexNames =
        (await db
                .customSelect(
                  "SELECT name FROM sqlite_master WHERE type = 'index' AND name IN "
                  "('idx_profiles_active_name', 'idx_users_profile_active_name', "
                  "'idx_attendance_profile_date');",
                )
                .get())
            .map((QueryRow row) => row.read<String>('name'))
            .toSet();
    expect(
      indexNames,
      containsAll(<String>[
        'idx_profiles_active_name',
        'idx_users_profile_active_name',
        'idx_attendance_profile_date',
      ]),
    );

    final int schemaVersion =
        (await db.customSelect('PRAGMA user_version;').getSingle()).read<int>(
          'user_version',
        );
    expect(schemaVersion, 3);
    expect(await db.customSelect('PRAGMA foreign_key_check;').get(), isEmpty);
  });
}
