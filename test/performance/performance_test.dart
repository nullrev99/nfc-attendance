import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/features/attendance/data/drift_attendance_repository.dart';
import 'package:nfc_attendance/features/attendance/domain/attendance_entity.dart';
import 'package:nfc_attendance/features/attendance/domain/nfc_scan_queue.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/reports/data/excel_export_service_impl.dart';
import 'package:nfc_attendance/features/reports/data/form_template_writer.dart';
import 'package:nfc_attendance/features/reports/domain/monthly_report_item.dart';
import 'package:nfc_attendance/features/schedule/data/drift_class_day_repository.dart';
import 'package:nfc_attendance/features/schedule/domain/class_day_models.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';

import '../support/aban_fixture.dart';

/// Regression guards for the performance targets (500 members, 50,000
/// attendance records on a file-backed SQLite database).
///
/// The measured numbers are printed (`PERF …`) for the test report. The hard
/// limits below are deliberately looser than the product targets so the suite
/// stays reliable on loaded laptops and shared CI runners; the product targets
/// and measured values are recorded in docs/TESTING.md.
void main() {
  late Directory dir;
  late AppDatabase db;
  late int profileId;
  late DriftUsersRepository users;
  late DriftAttendanceRepository attendance;
  late DriftClassDayRepository days;
  final DateTime seededAt = DateTime(2026, 6, 1, 9);

  String uidOf(int i) =>
      (0x04000000 + i).toRadixString(16).toUpperCase().padLeft(8, '0');

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('nfc_perf_');
    db = AppDatabase.forTesting(
      NativeDatabase(File('${dir.path}/perf.sqlite')),
    );
    profileId = (await db.select(db.profiles).getSingle()).id;
    users = DriftUsersRepository(db, clock: () => seededAt);
    attendance = DriftAttendanceRepository(db);
    days = DriftClassDayRepository(db, clock: () => seededAt);

    await days.addScheduleVersion(
      profileId: profileId,
      effectiveFrom: DayKey.fromJalali(1405, 1, 1),
      weekdays: satMonWed,
      expectedSessions: 13,
    );
    final List<int> ids = <int>[];
    for (int i = 0; i < 500; i++) {
      final int id = (await users.createUser(
        profileId: profileId,
        fullName: 'ورزشکار ${i.toString().padLeft(3, '0')}',
        ageGroup: 'زیر ۱۲ سال',
        sport: 'فوتبال',
      )).valueOrNull!;
      await users.assignCard(userId: id, rawUid: uidOf(i));
      ids.add(id);
    }
    // 100 distinct days per member → 50,000 rows, ending 1405/08/29.
    final DateTime end = DateTime(2026, 11, 20);
    final List<DateTime> dates = List<DateTime>.generate(
      100,
      (int k) => end.subtract(Duration(days: k)),
    );
    await db.batch((Batch b) {
      for (final int id in ids) {
        for (final DateTime d in dates) {
          b.insert(
            db.attendanceRecords,
            AttendanceRecordsCompanion.insert(
              userId: id,
              profileId: profileId,
              checkInTime: d.add(const Duration(hours: 17)),
              dateOnly:
                  '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
            ),
          );
        }
      }
    });
    final int count = await db.attendanceRecords.count().getSingle();
    expect(count, 50000);
  });

  tearDownAll(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  int ms(Stopwatch s) => s.elapsedMilliseconds;

  test(
    'known-card check-in stays far below 2 s (median and worst of 30)',
    () async {
      final List<int> times = <int>[];
      final DateTime day = DateTime(
        2026,
        11,
        21,
        17,
      ); // 1405/08/30, no rows yet
      for (int i = 0; i < 30; i++) {
        final Stopwatch s = Stopwatch()..start();
        final CheckInOutcome o = (await attendance.checkInByCardUid(
          uidOf(i),
          profileId: profileId,
          now: day,
        )).valueOrNull!;
        s.stop();
        expect(o, isA<CheckInSuccess>());
        times.add(s.elapsedMicroseconds);
      }
      times.sort();
      // ignore: avoid_print
      print(
        'PERF check-in median ${times[15] / 1000} ms, worst ${times.last / 1000} ms',
      );
      // Regression guard; product target is < 500 ms.
      expect(times.last, lessThan(2000 * 1000));
    },
  );

  test('30 rapid taps through the queue: zero lost, zero duplicated', () async {
    final DateTime day = DateTime(2026, 11, 22, 17);
    final NfcScanQueue queue = NfcScanQueue(
      processor: (String uid) =>
          attendance.checkInByCardUid(uid, profileId: profileId, now: day),
    );
    final Stopwatch s = Stopwatch()..start();
    for (int i = 100; i < 130; i++) {
      expect(queue.enqueueScan(uidOf(i)), ScanEnqueueResult.queued);
      queue.enqueueScan(uidOf(i)); // reader repeat of the same tap
    }
    final List<ProcessedScanEvent> ev = await queue.events.take(30).toList();
    s.stop();
    await queue.dispose();
    expect(
      ev
          .whereType<ProcessedScanOutcome>()
          .map((e) => e.outcome)
          .whereType<CheckInSuccess>(),
      hasLength(30),
    );
    final int rows =
        await (db.select(db.attendanceRecords)
              ..where((t) => t.dateOnly.equals('2026-11-22')))
            .get()
            .then((List<AttendanceRecord> r) => r.length);
    expect(rows, 30);
    // ignore: avoid_print
    print('PERF 30 queued taps ${ms(s)} ms total');
  });

  test('monthly report for 500 members < 1 s; Excel < 5 s', () async {
    final Stopwatch load = Stopwatch()..start();
    final PeriodInputs inputs = await days.loadPeriodInputs(
      profileId,
      DayRange.jalaliMonth(1405, 8),
    );
    final MonthlyReport r = MonthlyReport.build(
      month: const JalaliMonth(year: 1405, month: 8),
      inputs: inputs,
      today: afterAban,
    );
    load.stop();
    expect(r.items, hasLength(500));
    expect(r.heldSessions, 13);

    final List<int> template = File(
      ExcelExportServiceImpl.templateAsset,
    ).readAsBytesSync();
    final Stopwatch xl = Stopwatch()..start();
    final List<int> bytes = const FormTemplateWriter().write(r, template);
    xl.stop();
    expect(bytes.length, greaterThan(40000));
    // ignore: avoid_print
    print(
      'PERF report load+compute ${ms(load)} ms, Excel ${ms(xl)} ms, ${bytes.length} bytes',
    );
    // Regression guards; product targets are < 300 ms and < 2 s.
    expect(ms(load), lessThan(1000));
    expect(ms(xl), lessThan(5000));
  });

  test('dashboard first value with 50,000 records < 1 s', () async {
    final Stopwatch s = Stopwatch()..start();
    final DashboardStats stats = await attendance
        .watchDashboardStats(profileId, todayKey: '2026-11-21')
        .first;
    s.stop();
    // ignore: avoid_print
    print('PERF dashboard ${ms(s)} ms');
    expect(stats, isNotNull);
    // Regression guard; product target is < 300 ms.
    expect(ms(s), lessThan(1000));
  });
}
