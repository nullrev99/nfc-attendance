import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart' hide isNotNull;
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/core/errors/result.dart';
import 'package:nfc_attendance/features/attendance/data/drift_attendance_repository.dart';
import 'package:nfc_attendance/features/profiles/data/drift_profiles_repository.dart';
import 'package:nfc_attendance/features/profiles/domain/profile_entity.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';

void main() {
  late AppDatabase db;
  late DriftProfilesRepository profilesRepo;
  late DriftUsersRepository usersRepo;
  late DriftAttendanceRepository attendanceRepo;
  late int defaultProfileId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    profilesRepo = DriftProfilesRepository(db);
    usersRepo = DriftUsersRepository(db);
    attendanceRepo = DriftAttendanceRepository(db);
    defaultProfileId = (await db.select(db.profiles).getSingle()).id;
  });

  tearDown(() async {
    await db.close();
  });

  group('ProfilesRepository', () {
    test(
      'resolves and persists a valid fallback for legacy empty selection',
      () async {
        final Completer<void> emitted = Completer<void>();
        final List<ProfileEntity?> events = <ProfileEntity?>[];
        final StreamSubscription<ProfileEntity?> subscription = profilesRepo
            .watchActiveProfile()
            .listen((ProfileEntity? profile) {
              events.add(profile);
              if (events.length >= 2 && !emitted.isCompleted) {
                emitted.complete();
              }
            });
        await emitted.future.timeout(const Duration(seconds: 3));
        await subscription.cancel();

        expect(events.first?.id, defaultProfileId);
        expect(events.last?.id, defaultProfileId);
        final AppSetting setting = (await db.select(db.appSettings).get())
            .singleWhere(
              (AppSetting row) => row.key == SettingKeys.activeProfileId,
            );
        expect(setting.value, defaultProfileId.toString());
      },
    );

    test(
      'validates names, prevents duplicates, and blocks inactive selection',
      () async {
        expect((await profilesRepo.createProfile('   ')).isFailure, isTrue);
        expect(
          (await profilesRepo.createProfile('شعبه   شمال')).valueOrNull,
          isA<int>(),
        );
        final Result<int> duplicate = await profilesRepo.createProfile(
          ' شعبه شمال ',
        );
        expect(duplicate.isFailure, isTrue);
        expect(duplicate.failureOrNull, isA<DatabaseFailure>());

        final int secondProfileId = (await profilesRepo.createProfile(
          'پروفایل دوم',
        )).valueOrNull!;
        final Result<void> duplicateRename = await profilesRepo.renameProfile(
          profileId: secondProfileId,
          name: 'پروفایل اصلی',
        );
        expect(duplicateRename.isFailure, isTrue);

        final Result<void> renamed = await profilesRepo.renameProfile(
          profileId: secondProfileId,
          name: 'شعبه جنوب',
        );
        expect(renamed.isSuccess, isTrue);
        expect(
          (await profilesRepo.watchProfiles(includeInactive: true).first)
              .singleWhere(
                (ProfileEntity profile) => profile.id == secondProfileId,
              )
              .name,
          'شعبه جنوب',
        );

        final Result<void> disabled = await profilesRepo.setProfileActive(
          profileId: secondProfileId,
          isActive: false,
        );
        expect(disabled.isSuccess, isTrue);
        expect(await db.select(db.profiles).get(), hasLength(3));
        final Result<void> inactiveSelection = await profilesRepo.selectProfile(
          secondProfileId,
        );
        expect(inactiveSelection.isFailure, isTrue);
        expect(await profilesRepo.watchProfiles().first, hasLength(2));
        expect(
          await profilesRepo.watchProfiles(includeInactive: true).first,
          hasLength(3),
        );
      },
    );

    test(
      'keeps one active profile and switches away from a disabled selection',
      () async {
        final Result<void> disableLast = await profilesRepo.setProfileActive(
          profileId: defaultProfileId,
          isActive: false,
        );
        expect(disableLast.isFailure, isTrue);

        final int secondProfileId = (await profilesRepo.createProfile(
          'پروفایل دوم',
        )).valueOrNull!;
        await profilesRepo.selectProfile(secondProfileId);
        expect(
          (await profilesRepo.watchActiveProfile().first)?.id,
          secondProfileId,
        );

        final Result<void> disableSelected = await profilesRepo
            .setProfileActive(profileId: secondProfileId, isActive: false);
        expect(disableSelected.isSuccess, isTrue);
        expect(
          (await profilesRepo.watchActiveProfile().first)?.id,
          defaultProfileId,
        );

        final Result<void> deleteOnlyActive = await profilesRepo.deleteProfile(
          defaultProfileId,
        );
        expect(deleteOnlyActive.isFailure, isTrue);
        expect(await db.select(db.profiles).get(), hasLength(2));
      },
    );

    test(
      'deletes related data transactionally and selects a safe fallback',
      () async {
        final int secondProfileId = (await profilesRepo.createProfile(
          'پروفایل دوم',
        )).valueOrNull!;
        await profilesRepo.selectProfile(secondProfileId);
        final int userId = (await usersRepo.createUser(
          profileId: secondProfileId,
          fullName: 'کاربر قابل حذف',
          ageGroup: 'جوان',
          sport: 'فوتبال',
        )).valueOrNull!;
        await usersRepo.assignCard(userId: userId, rawUid: 'AB:CD:EF:01');
        final DateTime now = DateTime.now();
        expect(
          (await attendanceRepo.checkInByCardUid(
            'AB:CD:EF:01',
            profileId: secondProfileId,
            now: now,
          )).isSuccess,
          isTrue,
        );

        final Result<void> deleted = await profilesRepo.deleteProfile(
          secondProfileId,
        );
        expect(deleted.isSuccess, isTrue);
        expect(
          (await profilesRepo.watchActiveProfile().first)?.id,
          defaultProfileId,
        );
        expect(await db.select(db.profiles).get(), hasLength(1));
        expect(await db.select(db.users).get(), isEmpty);
        expect(await db.select(db.nfcCards).get(), isEmpty);
        expect(await db.select(db.attendanceRecords).get(), isEmpty);

        final Result<void> deleteLast = await profilesRepo.deleteProfile(
          defaultProfileId,
        );
        expect(deleteLast.isFailure, isTrue);
        expect(await db.select(db.profiles).get(), hasLength(1));
      },
    );

    test(
      'repairs a persisted selection that points to a missing profile',
      () async {
        await (db.update(db.appSettings)
              ..where((row) => row.key.equals(SettingKeys.activeProfileId)))
            .write(const AppSettingsCompanion(value: Value('99999')));

        final ProfileEntity? active = await profilesRepo
            .watchActiveProfile()
            .first;
        expect(active?.id, defaultProfileId);
      },
    );
  });
}
