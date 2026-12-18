import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/utils/date_x.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/errors/result.dart';
import 'package:nfc_attendance/features/attendance/data/drift_attendance_repository.dart';
import 'package:nfc_attendance/features/attendance/domain/attendance_entity.dart';
import 'package:nfc_attendance/features/attendance/domain/check_in_use_case.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';
import 'package:nfc_attendance/features/users/domain/user_entity.dart';

void main() {
  late AppDatabase db;
  late DriftUsersRepository usersRepo;
  late DriftAttendanceRepository attendanceRepo;
  late CheckInWithNfcUseCase checkIn;
  late int profileId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    usersRepo = DriftUsersRepository(db);
    attendanceRepo = DriftAttendanceRepository(db);
    checkIn = CheckInWithNfcUseCase(attendanceRepo);
    profileId = (await db.select(db.profiles).getSingle()).id;
  });

  tearDown(() async {
    await db.close();
  });

  group('CheckInWithNfcUseCase', () {
    test('returns CheckInUnknownCard when UID is not registered', () async {
      final Result<CheckInOutcome> res = await checkIn(
        'AA:BB:CC:DD',
        profileId: profileId,
      );
      expect(res.valueOrNull, isA<CheckInUnknownCard>());
    });

    test(
      'records first check-in and blocks duplicate on the same day',
      () async {
        final int userId = (await usersRepo.createUser(
          profileId: profileId,
          fullName: 'حسین کریمی',
          ageGroup: 'بزرگسال',
          sport: 'تکواندو',
        )).valueOrNull!;
        await usersRepo.assignCard(userId: userId, rawUid: '11:22:33:44');

        final DateTime day1Morning = DateTime(2026, 11, 26, 8, 30);
        final DateTime day1Evening = DateTime(2026, 11, 26, 18, 00);
        final DateTime day2Morning = DateTime(2026, 11, 27, 8, 30);

        final CheckInOutcome first = (await checkIn(
          '11:22:33:44',
          profileId: profileId,
          now: day1Morning,
        )).valueOrNull!;
        expect(first, isA<CheckInSuccess>());

        final CheckInOutcome duplicate = (await checkIn(
          '11223344',
          profileId: profileId,
          now: day1Evening,
        )).valueOrNull!;
        expect(duplicate, isA<CheckInAlreadyCheckedIn>());

        final CheckInOutcome nextDay = (await checkIn(
          '11:22:33:44',
          profileId: profileId,
          now: day2Morning,
        )).valueOrNull!;
        expect(nextDay, isA<CheckInSuccess>());
        expect(
          (await db.select(db.attendanceRecords).get()).every(
            (AttendanceRecord row) => !row.isManualEntry,
          ),
          isTrue,
        );
      },
    );

    test('returns CheckInUserInactive when user is soft-deleted', () async {
      final int userId = (await usersRepo.createUser(
        profileId: profileId,
        fullName: 'امیر حسینی',
        ageGroup: 'جوان',
        sport: 'جودو',
      )).valueOrNull!;
      await usersRepo.assignCard(userId: userId, rawUid: '22:33:44:55');
      await usersRepo.setUserActive(id: userId, isActive: false);

      final CheckInOutcome outcome = (await checkIn(
        '22:33:44:55',
        profileId: profileId,
      )).valueOrNull!;
      expect(outcome, isA<CheckInUserInactive>());
    });

    test('returns CheckInCardInactive when card is deactivated', () async {
      final int userId = (await usersRepo.createUser(
        profileId: profileId,
        fullName: 'مهدی نوری',
        ageGroup: 'بزرگسال',
        sport: 'بدنسازی',
      )).valueOrNull!;
      final NfcCardEntity card = (await usersRepo.assignCard(
        userId: userId,
        rawUid: '33:44:55:66',
      )).valueOrNull!;
      await usersRepo.deactivateCard(card.id);

      final CheckInOutcome outcome = (await checkIn(
        '33:44:55:66',
        profileId: profileId,
      )).valueOrNull!;
      expect(outcome, isA<CheckInCardInactive>());
    });

    test(
      'rejects cross-profile cards and scopes dashboard/history queries',
      () async {
        final int secondProfileId = await db
            .into(db.profiles)
            .insert(ProfilesCompanion.insert(name: 'پروفایل دوم'));
        final int firstUserId = (await usersRepo.createUser(
          profileId: profileId,
          fullName: 'کاربر اول',
          ageGroup: 'جوان',
          sport: 'فوتبال',
        )).valueOrNull!;
        final int secondUserId = (await usersRepo.createUser(
          profileId: secondProfileId,
          fullName: 'کاربر دوم',
          ageGroup: 'جوان',
          sport: 'والیبال',
        )).valueOrNull!;
        await usersRepo.assignCard(userId: firstUserId, rawUid: 'AA:10:10:10');
        await usersRepo.assignCard(userId: secondUserId, rawUid: 'AA:20:20:20');

        final DateTime now = DateTime.now();
        final CheckInOutcome wrongNfc = (await checkIn(
          'AA:20:20:20',
          profileId: profileId,
          now: now,
        )).valueOrNull!;
        final CheckInOutcome wrongManual =
            (await attendanceRepo.recordManualCheckIn(
              userId: secondUserId,
              profileId: profileId,
              date: now,
            )).valueOrNull!;
        expect(wrongNfc, isA<CheckInProfileMismatch>());
        expect(wrongManual, isA<CheckInProfileMismatch>());
        expect(await db.select(db.attendanceRecords).get(), isEmpty);

        final CheckInOutcome correct = (await checkIn(
          'AA:20:20:20',
          profileId: secondProfileId,
          now: now,
        )).valueOrNull!;
        expect(correct, isA<CheckInSuccess>());
        expect(
          (await db.select(db.attendanceRecords).get()).single.profileId,
          secondProfileId,
        );

        expect(
          await attendanceRepo
              .watchDailyAttendance(now, profileId: profileId)
              .first,
          isEmpty,
        );
        expect(
          await attendanceRepo
              .watchDailyAttendance(now, profileId: secondProfileId)
              .first,
          hasLength(1),
        );
        expect(
          await attendanceRepo
              .watchUserAttendance(secondUserId, profileId: profileId)
              .first,
          isEmpty,
        );
        expect(
          await attendanceRepo
              .watchUserAttendance(secondUserId, profileId: secondProfileId)
              .first,
          hasLength(1),
        );

        final DashboardStats firstStats = await attendanceRepo
            .watchDashboardStats(profileId, todayKey: toDateOnly(now))
            .first;
        final DashboardStats secondStats = await attendanceRepo
            .watchDashboardStats(secondProfileId, todayKey: toDateOnly(now))
            .first;
        expect(firstStats.presentTodayCount, 0);
        expect(firstStats.totalActiveUsersCount, 1);
        expect(secondStats.presentTodayCount, 1);
        expect(secondStats.totalActiveUsersCount, 1);
      },
    );

    test(
      'records manual check-in, prevents duplicate, and streams daily/user history',
      () async {
        final int userId = (await usersRepo.createUser(
          profileId: profileId,
          fullName: 'رضا طاهری',
          ageGroup: 'جوان',
          sport: 'فوتبال',
        )).valueOrNull!;
        await usersRepo.assignCard(userId: userId, rawUid: '44:55:66:77');

        final DateTime day = DateTime(2026, 11, 26, 9, 15);
        final CheckInOutcome manualFirst =
            (await attendanceRepo.recordManualCheckIn(
              userId: userId,
              profileId: profileId,
              date: day,
            )).valueOrNull!;
        expect(manualFirst, isA<CheckInSuccess>());

        final CheckInOutcome manualDup =
            (await attendanceRepo.recordManualCheckIn(
              userId: userId,
              profileId: profileId,
              date: day,
            )).valueOrNull!;
        expect(manualDup, isA<CheckInAlreadyCheckedIn>());

        final List<AttendanceRecordEntity> userHistory = await attendanceRepo
            .watchUserAttendance(userId, profileId: profileId)
            .first;
        expect(userHistory.length, 1);
        expect(userHistory.single.isManualEntry, isTrue);

        final List<DailyAttendanceEntry> daily = await attendanceRepo
            .watchDailyAttendance(day, profileId: profileId)
            .first;
        expect(daily.length, 1);
        expect(daily.first.user.fullName, 'رضا طاهری');
      },
    );
  });
}
