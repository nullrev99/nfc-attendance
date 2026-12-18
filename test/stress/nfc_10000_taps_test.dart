import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/features/attendance/data/drift_attendance_repository.dart';
import 'package:nfc_attendance/features/attendance/data/nfc_manager_service.dart';
import 'package:nfc_attendance/features/attendance/domain/attendance_entity.dart';
import 'package:nfc_attendance/features/attendance/domain/nfc_scan_queue.dart';
import 'package:nfc_attendance/features/attendance/domain/nfc_service.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/persian_weekday.dart';
import 'package:nfc_attendance/features/reports/data/excel_export_service_impl.dart';
import 'package:nfc_attendance/features/reports/data/form_template_writer.dart';
import 'package:nfc_attendance/features/reports/domain/monthly_report_item.dart';
import 'package:nfc_attendance/features/schedule/data/drift_class_day_repository.dart';
import 'package:nfc_attendance/features/schedule/domain/class_day_models.dart';
import 'package:xml/xml.dart';

import '../support/fake_nfc_platform.dart';

/// 10,000 consecutive NFC card taps across 2,500 members through the real
/// reader → service → queue → file-backed SQLite → midnight-settled report →
/// Excel `.xlsx` pipeline.
void main() {
  late Directory dir;
  late AppDatabase db;
  late int profileId;
  late DriftAttendanceRepository attendance;
  late DriftClassDayRepository scheduleRepo;
  const int members = 2500;
  const int inactive = 50;
  final DayKey regDay = DayKey.fromJalali(1405, 8, 1);
  final DateTime seededAt = DateTime(regDay.year, regDay.month, regDay.day, 9);

  List<int> bytesOf(int i) {
    final int v = 0x04000000 + i;
    return <int>[(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];
  }

  String uidOf(int i) => NfcManagerService.canonicalUidOf(bytesOf(i))!;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('nfc_10k_stress_');
    db = AppDatabase.forTesting(
      NativeDatabase(File('${dir.path}/s10k.sqlite')),
    );
    profileId = (await db.select(db.profiles).getSingle()).id;
    attendance = DriftAttendanceRepository(db);
    scheduleRepo = DriftClassDayRepository(db, clock: () => seededAt);

    await scheduleRepo.addScheduleVersion(
      profileId: profileId,
      effectiveFrom: regDay,
      weekdays: WeekdaySet.of(<PersianWeekday>{
        PersianWeekday.saturday,
        PersianWeekday.monday,
        PersianWeekday.wednesday,
      }),
      expectedSessions: 13,
    );

    // Seed 2,500 members and their NFC cards efficiently in a transaction.
    await db.transaction(() async {
      await db.batch((Batch b) {
        for (int i = 0; i < members; i++) {
          b.insert(
            db.users,
            UsersCompanion.insert(
              profileId: profileId,
              fullName: 'ورزشکار ${i.toString().padLeft(4, '0')}',
              ageGroup: i.isEven ? 'زیر ۱۲ سال' : 'نوجوان',
              sport: 'فوتبال',
              isActive: Value<bool>(i < members - inactive),
              createdAt: Value<DateTime>(seededAt),
            ),
          );
        }
      });
      final List<User> rows = await (db.select(
        db.users,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
      await db.batch((Batch b) {
        for (int i = 0; i < rows.length; i++) {
          final User u = rows[i];
          b.insert(
            db.nfcCards,
            NfcCardsCompanion.insert(
              uid: uidOf(i),
              userId: u.id,
              createdAt: Value<DateTime>(seededAt),
            ),
          );
          b.insert(
            db.membershipPeriods,
            MembershipPeriodsCompanion.insert(
              userId: u.id,
              profileId: profileId,
              startDay: regDay.key,
              endDay: Value<String?>(u.isActive ? null : regDay.key),
            ),
          );
        }
      });
    });
  });

  tearDownAll(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  test(
    '10,000 consecutive taps across 2,500 members register and export to Excel',
    () async {
      final Random rnd = Random(140510);
      final DayKey sessionDay = DayKey.fromJalali(1405, 8, 2); // Saturday
      DateTime now = DateTime(
        sessionDay.year,
        sessionDay.month,
        sessionDay.day,
        16,
      );

      final FakeNfcPlatform platform = FakeNfcPlatform();
      final NfcManagerService service = NfcManagerService(platform: platform);
      final NfcScanQueue queue = NfcScanQueue(
        clock: () => now,
        processor: (String uid) =>
            attendance.checkInByCardUid(uid, profileId: profileId, now: now),
      );
      final List<ProcessedScanEvent> processed = <ProcessedScanEvent>[];
      final StreamSubscription<ProcessedScanEvent> qSub = queue.events.listen(
        processed.add,
      );
      final Map<ScanEnqueueResult, int> enqueue = <ScanEnqueueResult, int>{};
      final List<String> readerErrors = <String>[];
      final StreamSubscription<NfcScanEvent> nSub = service
          .startSession()
          .listen((NfcScanEvent e) {
            switch (e) {
              case NfcTagDiscovered(canonicalUid: final String uid):
                final ScanEnqueueResult r = queue.enqueueScan(uid);
                enqueue[r] = (enqueue[r] ?? 0) + 1;
              case NfcScanError(:final failure):
                readerErrors.add(failure.message);
            }
          });
      await Future<void>.delayed(Duration.zero);
      expect(platform.open, isTrue);

      final Set<int> presentActive = <int>{};
      int expectQueued = 0, expectDebounced = 0, expectUnknown = 0;
      int expectAlready = 0, expectInactive = 0, expectUnreadable = 0;
      final Map<int, DateTime> lastAccepted = <int, DateTime>{};
      final Stopwatch total = Stopwatch()..start();

      for (int tap = 0; tap < 10000; tap++) {
        // 500ms-2000ms apart on the same day.
        now = now.add(Duration(milliseconds: 500 + rnd.nextInt(1500)));
        final int roll = rnd.nextInt(100);
        if (roll < 2) {
          expectUnreadable++;
          await platform.tapUnreadable();
          await Future<void>.delayed(Duration.zero);
          continue;
        }
        int card;
        if (roll < 5) {
          card = 90000 + rnd.nextInt(100); // unknown card
        } else if (roll < 12 && lastAccepted.isNotEmpty) {
          card = lastAccepted.keys.last; // rapid repeat
        } else {
          card = rnd.nextInt(members);
        }
        final DateTime? seen = lastAccepted[card];
        if (seen != null &&
            now.difference(seen) < const Duration(milliseconds: 1500)) {
          expectDebounced++;
        } else {
          expectQueued++;
          lastAccepted.remove(card);
          lastAccepted[card] = now;
          if (card >= 90000) {
            expectUnknown++;
          } else if (card >= members - inactive) {
            expectInactive++;
          } else if (!presentActive.add(card)) {
            expectAlready++;
          }
        }
        final int seenBefore = enqueue.values.fold(0, (int a, int b) => a + b);
        await platform.tap(bytesOf(card));
        while (enqueue.values.fold(0, (int a, int b) => a + b) == seenBefore ||
            processed.length < (enqueue[ScanEnqueueResult.queued] ?? 0)) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(queue.rememberedCardCount, lessThan(80));
      }
      total.stop();

      await nSub.cancel();
      await qSub.cancel();
      await queue.dispose();
      expect(platform.open, isFalse);

      final Iterable<CheckInOutcome> outcomes = processed
          .whereType<ProcessedScanOutcome>()
          .map((ProcessedScanOutcome e) => e.outcome);
      final List<AttendanceRecord> rows = await (db.select(
        db.attendanceRecords,
      )..where((t) => t.dateOnly.equals(sessionDay.key))).get();

      expect(readerErrors, hasLength(expectUnreadable));
      expect(enqueue[ScanEnqueueResult.queued] ?? 0, expectQueued);
      expect(enqueue[ScanEnqueueResult.duplicate] ?? 0, expectDebounced);
      expect(processed, hasLength(expectQueued));
      expect(processed.whereType<ProcessedScanError>(), isEmpty);
      expect(
        outcomes.whereType<CheckInSuccess>(),
        hasLength(presentActive.length),
      );
      expect(
        outcomes.whereType<CheckInAlreadyCheckedIn>(),
        hasLength(expectAlready),
      );
      expect(
        outcomes.whereType<CheckInUnknownCard>(),
        hasLength(expectUnknown),
      );
      expect(
        outcomes.whereType<CheckInUserInactive>(),
        hasLength(expectInactive),
      );
      expect(rows, hasLength(presentActive.length));

      // After midnight: settle the month and export all 2,500 members to Excel.
      final DayKey afterSession = sessionDay.addDays(1);
      final PeriodInputs inputs = await scheduleRepo.loadPeriodInputs(
        profileId,
        DayRange(regDay, sessionDay),
      );
      final MonthlyReport report = MonthlyReport.build(
        month: const JalaliMonth(year: 1405, month: 8),
        inputs: inputs,
        today: afterSession,
      );
      expect(report.items, hasLength(members));
      expect(report.heldSessions, 1);

      final List<int> templateBytes = File(
        ExcelExportServiceImpl.templateAsset,
      ).readAsBytesSync();
      final Stopwatch excelSw = Stopwatch()..start();
      final List<int> xlsx = const FormTemplateWriter().write(
        report,
        templateBytes,
      );
      excelSw.stop();

      final Archive arch = ZipDecoder().decodeBytes(xlsx);
      final XmlDocument sheet = XmlDocument.parse(
        utf8.decode(
          arch.findFile('xl/worksheets/sheet1.xml')!.content as List<int>,
        ),
      );
      final Map<String, XmlElement> cells = <String, XmlElement>{
        for (final XmlElement c in sheet.findAllElements('c'))
          if (c.getAttribute('r') != null) c.getAttribute('r')!: c,
      };
      expect(cells['AG1']!.getElement('v')!.innerText, '1');
      expect(cells['F4']!.findAllElements('t').single.innerText, '1405/08/02');

      int excelPresent = 0;
      int excelAbsent = 0;
      for (int i = 0; i < report.items.length; i++) {
        final int row = 5 + i;
        final MonthlyReportItem item = report.items[i];
        expect(cells['A$row']!.getElement('v')!.innerText, '${i + 1}');
        expect(
          cells['B$row']!.findAllElements('t').single.innerText,
          item.user.fullName,
        );
        final String? mark = cells['F$row']!
            .findAllElements('t')
            .firstOrNull
            ?.innerText;
        if (item.markOn(sessionDay) == SessionMark.present) {
          expect(mark, 'ح');
          excelPresent++;
        } else if (item.markOn(sessionDay) == SessionMark.absent) {
          expect(mark, 'غ');
          excelAbsent++;
        } else {
          expect(mark, isNull);
        }
      }
      expect(excelPresent, presentActive.length);
      expect(excelAbsent, (members - inactive) - presentActive.length);

      // Blank form export for 2,500 members also succeeds with zero marks.
      final List<int> blankXlsx = const FormTemplateWriter().write(
        report,
        templateBytes,
        blankForm: true,
      );
      final XmlDocument blankSheet = XmlDocument.parse(
        utf8.decode(
          ZipDecoder()
                  .decodeBytes(blankXlsx)
                  .findFile('xl/worksheets/sheet1.xml')!
                  .content
              as List<int>,
        ),
      );
      final XmlElement blankF5 = blankSheet
          .findAllElements('c')
          .firstWhere((XmlElement c) => c.getAttribute('r') == 'F5');
      expect(blankF5.findAllElements('t'), isEmpty);

      // ignore: avoid_print
      print(
        'STRESS 10000 taps / $members members: ${total.elapsedMilliseconds} ms, '
        'present=$excelPresent, absent=$excelAbsent, '
        'Excel=${excelSw.elapsedMilliseconds} ms (${xlsx.length} bytes)',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
