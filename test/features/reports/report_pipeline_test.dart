import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/features/attendance/data/drift_attendance_repository.dart';
import 'package:nfc_attendance/features/attendance/domain/attendance_entity.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/reports/data/excel_export_service_impl.dart';
import 'package:nfc_attendance/features/reports/data/form_template_writer.dart';
import 'package:nfc_attendance/features/reports/domain/monthly_report_item.dart';
import 'package:nfc_attendance/features/schedule/data/drift_class_day_repository.dart';
import 'package:nfc_attendance/features/schedule/domain/class_day_models.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';

import '../../support/aban_fixture.dart';

/// Database → repositories → rules → report, end to end, with the clock
/// moved through Aban 1405 the way a real month would go.
void main() {
  late AppDatabase db;
  late DateTime now;
  late DriftUsersRepository users;
  late DriftAttendanceRepository attendance;
  late DriftClassDayRepository days;
  late int profileId;

  DateTime at(int d, [int hour = 16]) {
    final DayKey k = j(d);
    return DateTime(k.year, k.month, k.day, hour, 30);
  }

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    now = at(1, 9);
    users = DriftUsersRepository(db, clock: () => now);
    attendance = DriftAttendanceRepository(db);
    days = DriftClassDayRepository(db, clock: () => now);
    profileId = (await db.select(db.profiles).getSingle()).id;
  });
  tearDown(() => db.close());

  Future<int> register(String name, String uid) async {
    final int id = (await users.createUser(
      profileId: profileId,
      fullName: name,
      ageGroup: 'زیر ۱۲ سال',
      sport: 'فوتبال',
    )).valueOrNull!;
    expect((await users.assignCard(userId: id, rawUid: uid)).isSuccess, isTrue);
    return id;
  }

  Future<void> tap(String uid, int day) async {
    final CheckInOutcome o = (await attendance.checkInByCardUid(
      uid,
      profileId: profileId,
      now: at(day),
    )).valueOrNull!;
    expect(o, isA<CheckInSuccess>(), reason: '$uid on $day');
  }

  test('report, day views and dashboard agree with the hand count', () async {
    expect(
      (await days.addScheduleVersion(
        profileId: profileId,
        effectiveFrom: j(1),
        weekdays: satMonWed,
        expectedSessions: 13,
      )).isSuccess,
      isTrue,
    );
    // Registered in reverse alphabetical order on purpose.
    final int zhina = await register('ژینا مرادی', '04:00:00:01');
    final int bahar = await register('بهار نیک‌نام', '04:00:00:02');
    final int ali = await register('علی رضایی', '04:00:00:03');

    for (final int d in abanSessionDays.where((int d) => d <= 13)) {
      await tap('04:00:00:03', d);
    }
    await tap('04:00:00:02', 2);
    await tap('04:00:00:02', 8); // Friday, no class
    await tap('04:00:00:01', 2);
    await tap('04:00:00:01', 4);

    now = at(13, 20);
    await users.setUserActive(id: zhina, isActive: false);

    now = at(16, 9);
    final int pouya = await register('پویا کریمی', '04:00:00:04');
    for (final int d in <int>[16, 18, 20, 23, 25, 27, 30]) {
      await tap('04:00:00:03', d);
    }
    await tap('04:00:00:04', 16);
    await tap('04:00:00:04', 20);
    await tap('04:00:00:04', 27);
    await tap('04:00:00:02', 16);
    await tap('04:00:00:02', 23);

    // After the month: close the 9th retroactively and add a forgotten
    // presence for بهار on the 11th.
    now = DateTime(2026, 11, 25, 10);
    expect(
      (await days.setDayOverride(
        profileId: profileId,
        day: j(9),
        type: DayOverrideType.closed,
        note: 'مسابقه',
      )).isSuccess,
      isTrue,
    );
    expect(
      (await days.addManualPresence(
        profileId: profileId,
        userId: bahar,
        day: j(11),
        reason: 'کارت همراهش نبود',
      )).isSuccess,
      isTrue,
    );

    final PeriodInputs inputs = await days.loadPeriodInputs(
      profileId,
      DayRange.jalaliMonth(1405, 8),
    );
    final MonthlyReport r = MonthlyReport.build(
      month: const JalaliMonth(year: 1405, month: 8),
      inputs: inputs,
      today: afterAban,
    );

    // Persian alphabetical order, whatever the registration order.
    expect(
      r.items.map((MonthlyReportItem e) => e.user.fullName).toList(),
      <String>['بهار نیک‌نام', 'پویا کریمی', 'ژینا مرادی', 'علی رضایی'],
    );

    expect(r.heldSessions, 12);
    expect(r.closedClassDays, 1);
    expect(r.warnings, <ReportWarning>[ReportWarning.expectedMismatch]);

    MonthlyReportItem of(int id) =>
        r.items.singleWhere((MonthlyReportItem e) => e.user.id == id);
    // علی: 12 held sessions, all present; the closed 9th is outside.
    expect((of(ali).presentCount, of(ali).absentCount), (12, 0));
    expect(of(ali).presencesOutsideSessions, 1);
    // بهار: 2, 11 (manual), 16, 23 → 4 of 12; Friday tap outside.
    expect((of(bahar).presentCount, of(bahar).absentCount), (4, 8));
    expect(of(bahar).presencesOutsideSessions, 1);
    // پویا joined on the 16th: 7 expected sessions.
    expect((of(pouya).presentCount, of(pouya).absentCount), (3, 4));
    // ژینا left on the 13th: 2, 4, 6, 11, 13 expected (9 is closed).
    expect((of(zhina).presentCount, of(zhina).absentCount), (2, 3));
    expect(of(zhina).user.isActive, isFalse);

    // The per-day view agrees on every day for every member.
    for (final DayKey d in DayRange.jalaliMonth(1405, 8).days) {
      final DayView v = buildDayView(inputs, d, afterAban);
      for (final MemberDay md in v.members) {
        final SessionMark m = of(md.member.userId).markOn(d);
        expect(
          m == SessionMark.absent,
          md.status == MemberDayStatus.absent,
          reason: '${md.member.fullName} $d',
        );
        expect(
          m == SessionMark.present,
          md.status == MemberDayStatus.present,
          reason: '${md.member.fullName} $d',
        );
      }
    }

    // The dashboard's present count for a day equals the day view's.
    final DashboardStats s = await attendance
        .watchDashboardStats(profileId, todayKey: j(16).key)
        .first;
    expect(
      s.presentTodayCount,
      buildDayView(inputs, j(16), afterAban).presentCount,
    );
    expect(s.presentTodayCount, 3);
  });

  test('today card taps enter report and Excel only after midnight', () async {
    expect(
      (await days.addScheduleVersion(
        profileId: profileId,
        effectiveFrom: j(6),
        weekdays: satMonWed,
        expectedSessions: 11,
      )).isSuccess,
      isTrue,
    );
    final int ali = await register('علی رضایی', '04:00:00:11');
    final int bahar = await register('بهار نیک‌نام', '04:00:00:12');

    // Wednesday 6 Aban is a class day; the swipe happens during that day.
    now = at(6, 17);
    await tap('04:00:00:11', 6);

    final PeriodInputs inputs = await days.loadPeriodInputs(
      profileId,
      DayRange.jalaliMonth(1405, 8),
    );
    MonthlyReport reportOn(DayKey today) => MonthlyReport.build(
      month: const JalaliMonth(year: 1405, month: 8),
      inputs: inputs,
      today: today,
    );

    // The same day: no official session, no absence, tap kept but outside.
    final MonthlyReport sameDay = reportOn(j(6));
    expect(sameDay.heldSessions, 0);
    // The month starts before this schedule, so there is no month-start
    // expected count to compare against.
    expect(sameDay.expectedSessions, isNull);
    // Today itself still counts as planned (not held) until tomorrow.
    expect(sameDay.remainingPlannedSessions, 11);
    expect(sameDay.warnings, contains(ReportWarning.monthInProgress));
    expect(sameDay.warnings, contains(ReportWarning.noSessionsYet));
    final MonthlyReportItem aliSame = sameDay.items.singleWhere(
      (MonthlyReportItem e) => e.user.id == ali,
    );
    final MonthlyReportItem baharSame = sameDay.items.singleWhere(
      (MonthlyReportItem e) => e.user.id == bahar,
    );
    expect(aliSame.presentCount, 0);
    expect(aliSame.absentCount, 0);
    expect(aliSame.presencesOutsideSessions, 1);
    expect(baharSame.absentCount, 0);

    final List<int> template = File(
      ExcelExportServiceImpl.templateAsset,
    ).readAsBytesSync();
    String sheetText(MonthlyReport r) {
      final Archive a = ZipDecoder().decodeBytes(
        const FormTemplateWriter().write(r, template),
      );
      return utf8.decode(
        a.findFile('xl/worksheets/sheet1.xml')!.content as List<int>,
      );
    }

    String? cellText(String xml, String ref) {
      final RegExpMatch? m = RegExp(
        '<c r="$ref"[^>]*?(?:/>|>(.*?)</c>)',
        dotAll: true,
      ).firstMatch(xml);
      if (m == null) return null;
      final String? inner = m.group(1);
      if (inner == null || inner.isEmpty) return null;
      return RegExp(r'<t[^>]*>(.*?)</t>').firstMatch(inner)?.group(1) ??
          RegExp(r'<v>(.*?)</v>').firstMatch(inner)?.group(1);
    }

    final String sameSheet = sheetText(sameDay);
    expect(cellText(sameSheet, 'AG1'), '0');
    expect(cellText(sameSheet, 'AE5'), '0');
    expect(cellText(sameSheet, 'AE6'), '0');
    expect(cellText(sameSheet, 'F5'), isNull);
    expect(cellText(sameSheet, 'F6'), isNull);

    // After local midnight the 6th is settled: the swipe is present, the
    // other member is absent for the held session.
    final MonthlyReport nextDay = reportOn(j(7));
    expect(nextDay.heldSessions, 1);
    expect(nextDay.sessions, <DayKey>[j(6)]);
    final MonthlyReportItem aliNext = nextDay.items.singleWhere(
      (MonthlyReportItem e) => e.user.id == ali,
    );
    final MonthlyReportItem baharNext = nextDay.items.singleWhere(
      (MonthlyReportItem e) => e.user.id == bahar,
    );
    expect((aliNext.presentCount, aliNext.absentCount), (1, 0));
    expect(aliNext.presencesOutsideSessions, 0);
    expect(aliNext.rate, 1.0);
    expect((baharNext.presentCount, baharNext.absentCount), (0, 1));
    expect(baharNext.rate, 0.0);

    final String nextSheet = sheetText(nextDay);
    expect(cellText(nextSheet, 'AG1'), '1');
    // Rows follow Persian alphabetical order: بهار is row 5, علی is row 6.
    expect(cellText(nextSheet, 'B5'), 'بهار نیک‌نام');
    expect(cellText(nextSheet, 'F5'), 'غ');
    expect(cellText(nextSheet, 'AE5'), '0');
    expect(cellText(nextSheet, 'B6'), 'علی رضایی');
    expect(cellText(nextSheet, 'F6'), 'ح');
    expect(cellText(nextSheet, 'AE6'), '1');
  });
}
