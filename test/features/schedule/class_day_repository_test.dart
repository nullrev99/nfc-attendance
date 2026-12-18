import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/core/errors/result.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart'
    as rules;
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/persian_weekday.dart';
import 'package:nfc_attendance/features/schedule/data/drift_class_day_repository.dart';
import 'package:nfc_attendance/features/schedule/domain/class_day_models.dart';
import 'package:nfc_attendance/features/schedule/domain/class_day_repository.dart';

/// Aban 1405 (the template's month): 2026-10-23 … 2026-11-21.
final DayRange aban = DayRange.jalaliMonth(1405, 8);
final WeekdaySet satMonWed = WeekdaySet.of(<PersianWeekday>[
  PersianWeekday.saturday,
  PersianWeekday.monday,
  PersianWeekday.wednesday,
]);
DayKey j(int d) => DayKey.fromJalali(1405, 8, d);

void main() {
  late AppDatabase db;
  late DateTime now;
  late DriftClassDayRepository repo;
  late int profileId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    now = DateTime(2026, 11, 25, 10); // after Aban
    repo = DriftClassDayRepository(db, clock: () => now);
    profileId = (await db.select(db.profiles).getSingle()).id;
  });
  tearDown(() => db.close());

  Future<int> member(String name, DayKey start, {DayKey? end}) async {
    final int id = await db
        .into(db.users)
        .insert(
          UsersCompanion.insert(
            profileId: profileId,
            fullName: name,
            ageGroup: 'زیر ۱۲ سال',
            sport: 'فوتبال',
          ),
        );
    await db
        .into(db.membershipPeriods)
        .insert(
          MembershipPeriodsCompanion.insert(
            userId: id,
            profileId: profileId,
            startDay: start.key,
            endDay: Value<String?>(end?.key),
          ),
        );
    return id;
  }

  Future<void> tap(int userId, DayKey day) async {
    final int card = await db
        .into(db.nfcCards)
        .insert(
          NfcCardsCompanion.insert(
            uid:
                'C${userId.toString().padLeft(3, '0')}${day.key.replaceAll('-', '')}',
            userId: userId,
          ),
        );
    await db
        .into(db.attendanceRecords)
        .insert(
          AttendanceRecordsCompanion.insert(
            userId: userId,
            profileId: profileId,
            cardId: Value<int?>(card),
            checkInTime: DateTime(day.year, day.month, day.day, 17),
            dateOnly: day.key,
          ),
        );
  }

  Future<void> schedule([
    DayKey? from,
    WeekdaySet? days,
    int expected = 13,
  ]) async {
    final Result<int> r = await repo.addScheduleVersion(
      profileId: profileId,
      effectiveFrom: from ?? aban.first,
      weekdays: days ?? satMonWed,
      expectedSessions: expected,
    );
    expect(r.isSuccess, isTrue, reason: '${r.failureOrNull}');
  }

  Future<rules.PeriodResult> period([DayKey? today]) async =>
      (await repo.loadPeriodInputs(
        profileId,
        aban,
      )).compute(aban, today ?? DayKey.fromDateTime(now));

  String marks(rules.PeriodResult p, int i) => p.members[i].marks
      .map(
        (rules.SessionMark m) => switch (m) {
          rules.SessionMark.present => 'ح',
          rules.SessionMark.absent => 'غ',
          rules.SessionMark.notExpected => '-',
        },
      )
      .join();

  group('schedule', () {
    test('validation messages are Persian and specific', () async {
      final Result<int> r = await repo.addScheduleVersion(
        profileId: profileId,
        effectiveFrom: aban.first,
        weekdays: WeekdaySet.empty,
        expectedSessions: 0,
      );
      final ValidationFailure f = r.failureOrNull! as ValidationFailure;
      expect(f.fieldErrors['weekdays'], 'دست‌کم یک روز کلاس را انتخاب کنید.');
      expect(f.fieldErrors['expectedSessions'], contains('۱ تا ۳۱'));
      expect(await db.select(db.scheduleVersions).get(), isEmpty);
    });

    test('reproduces the template: 13 sessions in Aban 1405', () async {
      await member('الف', aban.first);
      await schedule();
      final rules.PeriodResult p = await period();
      expect(p.sessions.map((DayKey d) => d.toJalali().day), <int>[
        2,
        4,
        6,
        9,
        11,
        13,
        16,
        18,
        20,
        23,
        25,
        27,
        30,
      ]);
      expect(p.heldSessions, 13);
      expect(p.hasExpectedMismatch, isFalse);
    });

    test('no schedule: no sessions and no invented absences', () async {
      final int a = await member('الف', aban.first);
      await tap(a, j(2));
      final rules.PeriodResult p = await period();
      expect(p.sessions, isEmpty);
      expect(p.hasDaysWithoutSchedule, isTrue);
      expect(p.members.single.absentCount, 0);
      expect(p.members.single.presencesOutsideSessions, <DayKey>[j(2)]);
    });

    test('a change mid-month never rewrites earlier days', () async {
      await member('الف', aban.first);
      await schedule();
      final rules.PeriodResult before = await period();
      // From 1405/08/15 (Thursday) on: Sunday and Tuesday.
      await schedule(
        j(15),
        WeekdaySet.of(<PersianWeekday>[
          PersianWeekday.sunday,
          PersianWeekday.tuesday,
        ]),
      );
      final rules.PeriodResult after = await period();
      final List<DayKey> early = before.sessions
          .where((DayKey d) => d.isBefore(j(15)))
          .toList();
      expect(
        after.sessions.where((DayKey d) => d.isBefore(j(15))).toList(),
        early,
      );
      expect(
        after.sessions
            .where((DayKey d) => !d.isBefore(j(15)))
            .map((DayKey d) => PersianWeekday.of(d))
            .toSet(),
        <PersianWeekday>{PersianWeekday.sunday, PersianWeekday.tuesday},
      );
      final List<AuditEntry> log = await repo.watchAuditLog().first;
      expect(log.first.action, 'schedule.change');
      expect(log.first.before, contains('"weekdaysMask":${satMonWed.mask}'));
    });

    test('form header is saved, trimmed and audited', () async {
      final Result<void> r = await repo.updateFormHeader(
        profileId: profileId,
        header: const ProfileFormHeader(
          sport: ' فوتبال ',
          baseName: 'پایگاه نمونه',
          classHours: '۱۷ الی ۱۸:۳۰',
          ageGroup: '',
        ),
      );
      expect(r.isSuccess, isTrue);
      final ProfileSchedule s = await repo.watchSchedule(profileId).first;
      expect(s.header.sport, 'فوتبال');
      expect(s.header.classHours, '۱۷ الی ۱۸:۳۰');
      expect(s.header.ageGroup, isNull);
      expect(s.legacyMonthlySessions, 26);
      expect(
        (await repo.watchAuditLog().first).first.action,
        'profile.form_header',
      );

      final Result<void> bad = await repo.updateFormHeader(
        profileId: profileId,
        header: ProfileFormHeader(classHours: 'x' * 41),
      );
      expect(
        (bad.failureOrNull! as ValidationFailure).fieldErrors['classHours'],
        contains('۴۰'),
      );
    });
  });

  group('closure', () {
    test(
      'closed day: zero absences, taps kept, undo restores exactly',
      () async {
        final int a = await member('الف', aban.first);
        final int b = await member('ب', aban.first);
        await schedule();
        await tap(a, j(4));
        final rules.PeriodResult open = await period();
        expect(open.members[1].marks[1], rules.SessionMark.absent);

        final Result<void> r = await repo.setDayOverride(
          profileId: profileId,
          day: j(4),
          type: rules.DayOverrideType.closed,
          note: 'تعطیل رسمی',
        );
        expect(r.isSuccess, isTrue);
        final rules.PeriodResult closed = await period();
        expect(closed.heldSessions, 12);
        expect(closed.sessions, isNot(contains(j(4))));
        expect(closed.members[1].absentCount, open.members[1].absentCount - 1);
        expect(closed.members[0].presencesOutsideSessions, <DayKey>[j(4)]);
        // The tap itself is still stored.
        expect(
          await (db.select(
            db.attendanceRecords,
          )..where((t) => t.userId.equals(a))).get(),
          hasLength(1),
        );

        expect(
          (await repo.clearDayOverride(
            profileId: profileId,
            day: j(4),
          )).isSuccess,
          isTrue,
        );
        final rules.PeriodResult undone = await period();
        expect(undone.sessions, open.sessions);
        for (int i = 0; i < 2; i++) {
          expect(marks(undone, i), marks(open, i));
        }

        final List<AuditEntry> log = await repo.watchAuditLog().first;
        expect(log[0].action, 'day.undo');
        expect(log[1].action, 'day.close');
        expect(log[1].after, contains('"presencesKept":1'));
        expect(log[1].after, contains('تعطیل رسمی'));
        expect(b, isPositive);
      },
    );

    test('closing twice replaces the note; undo of nothing fails', () async {
      await schedule();
      await repo.setDayOverride(
        profileId: profileId,
        day: j(6),
        type: rules.DayOverrideType.closed,
      );
      await repo.setDayOverride(
        profileId: profileId,
        day: j(6),
        type: rules.DayOverrideType.closed,
        note: 'مسابقه',
      );
      final List<DayOverride> rows = await db.select(db.dayOverrides).get();
      expect(rows.single.note, 'مسابقه');
      final Result<void> r = await repo.clearDayOverride(
        profileId: profileId,
        day: j(7),
      );
      expect(r.failureOrNull, isA<NotFoundFailure>());
    });

    test('future days may be pre-closed', () async {
      now = DateTime(2026, 11, 1, 9); // 1405/08/10
      await member('الف', aban.first);
      await schedule();
      await repo.setDayOverride(
        profileId: profileId,
        day: j(25),
        type: rules.DayOverrideType.closed,
      );
      final rules.PeriodResult p = await period();
      // Sessions so far: 2,4,6,9 (today, the 10th, is not a class day).
      expect(p.heldSessions, 4);
      // Remaining planned: 11,13,16,18,20,23,27,30 (25 closed).
      expect(p.remainingPlannedSessions, 8);
    });
  });

  group('extra session and corrections', () {
    test('extra session on a Friday counts as a held session', () async {
      final int a = await member('الف', aban.first);
      await member('ب', aban.first);
      await schedule();
      await tap(a, j(8)); // Friday
      await repo.setDayOverride(
        profileId: profileId,
        day: j(8),
        type: rules.DayOverrideType.extraSession,
      );
      final rules.PeriodResult p = await period();
      expect(p.heldSessions, 14);
      expect(p.extraSessions, 1);
      final int idx = p.sessions.indexOf(j(8));
      expect(p.members[0].marks[idx], rules.SessionMark.present);
      expect(p.members[1].marks[idx], rules.SessionMark.absent);
    });

    test('manual presence: needs a reason, no card, no duplicates', () async {
      final int a = await member('الف', aban.first);
      await schedule();

      final Result<int> noReason = await repo.addManualPresence(
        profileId: profileId,
        userId: a,
        day: j(9),
        reason: '  ',
      );
      expect(noReason.failureOrNull, isA<ValidationFailure>());

      final Result<int> ok = await repo.addManualPresence(
        profileId: profileId,
        userId: a,
        day: j(9),
        reason: 'کارت همراه نداشت',
      );
      expect(ok.isSuccess, isTrue);
      final AttendanceRecord rec = await (db.select(
        db.attendanceRecords,
      )..where((t) => t.id.equals(ok.valueOrNull!))).getSingle();
      expect(rec.cardId, isNull);
      expect(rec.isManualEntry, isTrue);
      expect(rec.note, 'کارت همراه نداشت');
      expect(rec.dateOnly, j(9).key);

      final Result<int> dup = await repo.addManualPresence(
        profileId: profileId,
        userId: a,
        day: j(9),
        reason: 'دوباره',
      );
      expect(dup.failureOrNull!.message, contains('قبلاً'));

      final Result<int> future = await repo.addManualPresence(
        profileId: profileId,
        userId: a,
        day: DayKey.fromDateTime(now).addDays(1),
        reason: 'آینده',
      );
      expect(future.failureOrNull!.message, contains('آینده'));

      final rules.PeriodResult p = await period();
      expect(
        p.members.single.marks[p.sessions.indexOf(j(9))],
        rules.SessionMark.present,
      );
      expect(
        (await repo.watchAuditLog().first).first.action,
        'attendance.manual_add',
      );
    });

    test('removing a presence restores the absence and is traced', () async {
      final int a = await member('الف', aban.first);
      await schedule();
      await tap(a, j(11));
      final int recId = (await db.select(db.attendanceRecords).getSingle()).id;
      final Result<void> noReason = await repo.removePresence(
        recordId: recId,
        reason: '',
      );
      expect(noReason.isFailure, isTrue);
      expect(
        (await repo.removePresence(
          recordId: recId,
          reason: 'اشتباه ثبت شد',
        )).isSuccess,
        isTrue,
      );
      final rules.PeriodResult p = await period();
      expect(
        p.members.single.marks[p.sessions.indexOf(j(11))],
        rules.SessionMark.absent,
      );
      final AuditEntry e = (await repo.watchAuditLog().first).first;
      expect(e.action, 'attendance.remove');
      expect(e.before, contains('"day":"${j(11).key}"'));
      expect(e.after, contains('اشتباه ثبت شد'));
    });
  });

  group('derivation', () {
    test('mid-month joiner and leaver: absences only while a member', () async {
      await member('الف', j(16));
      await member('ب', aban.first, end: j(9));
      await schedule();
      final rules.PeriodResult p = await period();
      // Sessions: 2,4,6,9,11,13 | 16,18,20,23,25,27,30
      expect(marks(p, 0), '------غغغغغغغ');
      expect(marks(p, 1), 'غغغغ---------');
    });

    test('loading twice gives identical results (idempotent)', () async {
      final int a = await member('الف', aban.first);
      await schedule();
      await tap(a, j(2));
      final rules.PeriodResult x = await period();
      final rules.PeriodResult y = await period();
      expect(x.sessions, y.sessions);
      expect(marks(x, 0), marks(y, 0));
      expect(x.members.single.presentCount, y.members.single.presentCount);
    });

    test('watchPeriodInputs re-derives after every edit', () async {
      final int a = await member('الف', aban.first);
      await schedule();
      final StreamQueue<PeriodInputs> q = StreamQueue<PeriodInputs>(
        repo.watchPeriodInputs(profileId, aban),
      );
      expect((await q.next).presences, isEmpty);
      await repo.addManualPresence(
        profileId: profileId,
        userId: a,
        day: j(2),
        reason: 'دستی',
      );
      PeriodInputs next = await q.next;
      while (next.presences.isEmpty) {
        next = await q.next;
      }
      expect(next.presences.single.day, j(2));
      await q.cancel();
    });

    test('day view: today, past and closed statuses', () async {
      now = DateTime(2026, 11, 4, 18); // 1405/08/13, a Wednesday
      final int a = await member('الف', aban.first);
      final int b = await member('ب', aban.first);
      await member('ج', j(20)); // joins later: hidden on the 13th
      await schedule();
      await tap(a, j(13));
      await tap(b, j(9));
      await repo.setDayOverride(
        profileId: profileId,
        day: j(9),
        type: rules.DayOverrideType.closed,
      );
      final PeriodInputs inputs = await repo.loadPeriodInputs(profileId, aban);
      final DayKey today = DayKey.fromDateTime(now);

      final DayView t = buildDayView(inputs, j(13), today);
      expect(t.timing, rules.DayTiming.today);
      expect(t.members.map((MemberDay m) => m.status), <MemberDayStatus>[
        MemberDayStatus.present,
        MemberDayStatus.notYetTapped,
      ]);
      expect(t.notYetCount, 1);
      expect(t.expectedCount, 2);

      final DayView past = buildDayView(inputs, j(11), today);
      expect(past.absentCount, 2);

      final DayView closed = buildDayView(inputs, j(9), today);
      expect(closed.classification, rules.DayClassification.closed);
      expect(closed.override?.type, rules.DayOverrideType.closed);
      expect(closed.members[1].status, MemberDayStatus.presentOutsideSession);
      expect(closed.absentCount, 0);
      expect(closed.expectedCount, 0);
    });
  });
}

/// Minimal pull-based reader for a broadcast or single-subscription stream.
final class StreamQueue<T> {
  StreamQueue(Stream<T> s) {
    _sub = s.listen((T v) {
      if (_waiting.isNotEmpty) {
        _waiting.removeAt(0).complete(v);
      } else {
        _buffer.add(v);
      }
    });
  }

  late final StreamSubscription<T> _sub;
  final List<T> _buffer = <T>[];
  final List<Completer<T>> _waiting = <Completer<T>>[];

  Future<T> get next {
    if (_buffer.isNotEmpty) return Future<T>.value(_buffer.removeAt(0));
    final Completer<T> c = Completer<T>();
    _waiting.add(c);
    return c.future.timeout(const Duration(seconds: 5));
  }

  Future<void> cancel() => _sub.cancel();
}
