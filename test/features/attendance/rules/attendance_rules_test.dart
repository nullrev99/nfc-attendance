import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/persian_weekday.dart';
import 'package:shamsi_date/shamsi_date.dart';

DayKey j(int y, int m, int d) => DayKey.fromJalali(y, m, d);

final WeekdaySet satMonWed = WeekdaySet.of(const <PersianWeekday>[
  PersianWeekday.saturday,
  PersianWeekday.monday,
  PersianWeekday.wednesday,
]);

ScheduleVersion sched(DayKey from, WeekdaySet days, {int expected = 13}) =>
    ScheduleVersion(
      effectiveFrom: from,
      weekdays: days,
      expectedSessions: expected,
    );

MemberInput member(
  int id, {
  DayKey? start,
  DayKey? end,
  Set<DayKey> present = const <DayKey>{},
  List<MembershipPeriod>? periods,
}) => MemberInput(
  userId: id,
  membership:
      periods ??
      <MembershipPeriod>[
        MembershipPeriod(start: start ?? DayKey(2000, 1, 1), end: end),
      ],
  presentDays: present,
);

void main() {
  group('DayKey', () {
    test('parses and formats strict keys', () {
      expect(DayKey.parse('2026-10-24').key, '2026-10-24');
      expect(DayKey.tryParse('2026-1-24'), isNull);
      expect(DayKey.tryParse('2025-02-29'), isNull);
      expect(DayKey.tryParse('2024-02-29')?.key, '2024-02-29');
      expect(DayKey.tryParse('abcd-ef-gh'), isNull);
      expect(() => DayKey.parse('x'), throwsFormatException);
    });

    test('local tap at 23:59:59 and 00:00:01 fall on different days', () {
      final DayKey a = DayKey.fromDateTime(DateTime(2026, 3, 20, 23, 59, 59));
      final DayKey b = DayKey.fromDateTime(DateTime(2026, 3, 21, 0, 0, 1));
      expect(a.key, '2026-03-20');
      expect(b.key, '2026-03-21');
      expect(a.daysUntil(b), 1);
    });

    test('fromDateTime converts UTC instants to the local day', () {
      final DateTime utc = DateTime.utc(2026, 1, 1, 12);
      expect(DayKey.fromDateTime(utc), DayKey.fromDateTime(utc.toLocal()));
    });

    test('arithmetic crosses month and year boundaries', () {
      expect(DayKey(2026, 12, 31).addDays(1).key, '2027-01-01');
      expect(DayKey(2024, 2, 28).addDays(1).key, '2024-02-29');
      expect(DayKey(2026, 1, 1).addDays(-1).key, '2025-12-31');
    });

    test('ordering, equality and Jalali round trip', () {
      final DayKey a = DayKey(2026, 1, 1);
      final DayKey b = DayKey(2026, 1, 2);
      expect(a.isBefore(b), isTrue);
      expect(b.isAfter(a), isTrue);
      expect(a, DayKey.parse('2026-01-01'));
      expect(a.hashCode, DayKey.parse('2026-01-01').hashCode);
      expect(a.toString(), '2026-01-01');
      final Jalali jl = j(1405, 8, 2).toJalali();
      expect(<int>[jl.year, jl.month, jl.day], <int>[1405, 8, 2]);
      expect(a.toLocalDateTime(), DateTime(2026, 1, 1));
    });
  });

  group('DayRange', () {
    test('Jalali month lengths, including leap and non-leap Esfand', () {
      expect(DayRange.jalaliMonth(1405, 1).length, 31);
      expect(DayRange.jalaliMonth(1405, 7).length, 30);
      expect(DayRange.jalaliMonth(1405, 8).length, 30);
      // 1403 is a leap year (Esfand has 30 days); 1404 is not.
      expect(Jalali(1403).isLeapYear(), isTrue);
      expect(DayRange.jalaliMonth(1403, 12).length, 30);
      expect(Jalali(1404).isLeapYear(), isFalse);
      expect(DayRange.jalaliMonth(1404, 12).length, 29);
    });

    test('Jalali month first/last days map to known Gregorian dates', () {
      final DayRange aban = DayRange.jalaliMonth(1405, 8);
      expect(aban.first.key, '2026-10-23');
      expect(aban.last.key, '2026-11-21');
      // Dey 1405 spans the Gregorian new year.
      final DayRange dey = DayRange.jalaliMonth(1405, 10);
      expect(dey.first.year, 2026);
      expect(dey.last.year, 2027);
      expect(dey.days.length, dey.length);
      expect(dey.contains(DayKey(2027, 1, 1)), isTrue);
      expect(dey.contains(dey.last.addDays(1)), isFalse);
    });
  });

  group('PersianWeekday', () {
    test('maps every Dart weekday', () {
      expect(
        PersianWeekday.fromDartWeekday(DateTime.saturday),
        PersianWeekday.saturday,
      );
      expect(
        PersianWeekday.fromDartWeekday(DateTime.sunday),
        PersianWeekday.sunday,
      );
      expect(
        PersianWeekday.fromDartWeekday(DateTime.monday),
        PersianWeekday.monday,
      );
      expect(
        PersianWeekday.fromDartWeekday(DateTime.tuesday),
        PersianWeekday.tuesday,
      );
      expect(
        PersianWeekday.fromDartWeekday(DateTime.wednesday),
        PersianWeekday.wednesday,
      );
      expect(
        PersianWeekday.fromDartWeekday(DateTime.thursday),
        PersianWeekday.thursday,
      );
      expect(
        PersianWeekday.fromDartWeekday(DateTime.friday),
        PersianWeekday.friday,
      );
      expect(() => PersianWeekday.fromDartWeekday(0), throwsRangeError);
      expect(() => PersianWeekday.fromDartWeekday(8), throwsRangeError);
    });

    test('agrees with shamsi_date weekDay (1 = Saturday) for 800 days', () {
      DayKey d = DayKey(2025, 3, 1);
      for (int i = 0; i < 800; i++) {
        expect(
          PersianWeekday.of(d).index + 1,
          d.toJalali().weekDay,
          reason: d.key,
        );
        d = d.addDays(1);
      }
    });

    test('known template dates: Aban 1405 sessions are Sat/Mon/Wed', () {
      expect(PersianWeekday.of(j(1405, 8, 2)), PersianWeekday.saturday);
      expect(PersianWeekday.of(j(1405, 8, 4)), PersianWeekday.monday);
      expect(PersianWeekday.of(j(1405, 8, 6)), PersianWeekday.wednesday);
      expect(PersianWeekday.of(j(1405, 8, 30)), PersianWeekday.saturday);
    });

    test('labels are Persian, Saturday first', () {
      expect(PersianWeekday.values.map((d) => d.label).toList(), <String>[
        'شنبه',
        'یکشنبه',
        'دوشنبه',
        'سه‌شنبه',
        'چهارشنبه',
        'پنجشنبه',
        'جمعه',
      ]);
    });
  });

  group('WeekdaySet', () {
    test('mask encoding is stable and validated', () {
      expect(satMonWed.mask, 0x01 | 0x04 | 0x10);
      expect(WeekdaySet.fromMask(satMonWed.mask), satMonWed);
      expect(satMonWed.days, <PersianWeekday>[
        PersianWeekday.saturday,
        PersianWeekday.monday,
        PersianWeekday.wednesday,
      ]);
      expect(WeekdaySet.empty.isEmpty, isTrue);
      expect(satMonWed.isEmpty, isFalse);
      expect(() => WeekdaySet.fromMask(128), throwsRangeError);
      expect(() => WeekdaySet.fromMask(-1), throwsRangeError);
      expect(satMonWed.hashCode, WeekdaySet.fromMask(0x15).hashCode);
      expect(satMonWed.toString(), contains('saturday'));
    });
  });

  group('schedule resolution', () {
    test('latest version with effectiveFrom <= day wins', () {
      final ScheduleVersion v1 = sched(j(1405, 1, 1), satMonWed);
      final ScheduleVersion v2 = sched(
        j(1405, 8, 15),
        WeekdaySet.of(const <PersianWeekday>[PersianWeekday.sunday]),
      );
      final List<ScheduleVersion> all = <ScheduleVersion>[v2, v1];
      expect(AttendanceRules.scheduleOn(j(1404, 12, 29), all), isNull);
      expect(AttendanceRules.scheduleOn(j(1405, 8, 14), all), same(v1));
      expect(AttendanceRules.scheduleOn(j(1405, 8, 15), all), same(v2));
      expect(AttendanceRules.scheduleOn(j(1405, 9, 1), all), same(v2));
    });

    test('later-listed version wins on the same effective date', () {
      final ScheduleVersion a = sched(j(1405, 1, 1), satMonWed);
      final ScheduleVersion b = sched(j(1405, 1, 1), WeekdaySet.empty);
      expect(
        AttendanceRules.scheduleOn(j(1405, 2, 1), <ScheduleVersion>[a, b]),
        same(b),
      );
    });
  });

  group('classify', () {
    final List<ScheduleVersion> s = <ScheduleVersion>[
      sched(j(1405, 1, 1), satMonWed),
    ];
    final DayKey sat = j(1405, 8, 2);
    final DayKey sun = j(1405, 8, 3);

    test('no override', () {
      expect(
        AttendanceRules.classify(sat, schedules: s),
        DayClassification.classDayHeld,
      );
      expect(
        AttendanceRules.classify(sun, schedules: s),
        DayClassification.notClassDay,
      );
      expect(
        AttendanceRules.classify(sat, schedules: const []),
        DayClassification.noSchedule,
      );
    });

    test('closed beats everything', () {
      for (final DayKey d in <DayKey>[sat, sun]) {
        expect(
          AttendanceRules.classify(
            d,
            schedules: s,
            override: DayOverride(day: d, type: DayOverrideType.closed),
          ),
          DayClassification.closed,
        );
      }
      expect(
        AttendanceRules.classify(
          sat,
          schedules: const [],
          override: DayOverride(day: sat, type: DayOverrideType.closed),
        ),
        DayClassification.closed,
      );
    });

    test('extra session and held', () {
      for (final DayOverrideType t in <DayOverrideType>[
        DayOverrideType.extraSession,
        DayOverrideType.held,
      ]) {
        expect(
          AttendanceRules.classify(
            sun,
            schedules: s,
            override: DayOverride(day: sun, type: t),
          ),
          DayClassification.extraSession,
        );
        expect(
          AttendanceRules.classify(
            sat,
            schedules: s,
            override: DayOverride(day: sat, type: t),
          ),
          DayClassification.classDayHeld,
        );
        expect(
          AttendanceRules.classify(
            sat,
            schedules: const [],
            override: DayOverride(day: sat, type: t),
          ),
          DayClassification.extraSession,
        );
      }
    });

    test('isSession', () {
      expect(DayClassification.classDayHeld.isSession, isTrue);
      expect(DayClassification.extraSession.isSession, isTrue);
      expect(DayClassification.closed.isSession, isFalse);
      expect(DayClassification.notClassDay.isSession, isFalse);
      expect(DayClassification.noSchedule.isSession, isFalse);
    });

    test('timing', () {
      expect(AttendanceRules.timing(sat, sun), DayTiming.past);
      expect(AttendanceRules.timing(sat, sat), DayTiming.today);
      expect(AttendanceRules.timing(sun, sat), DayTiming.future);
    });
  });

  group('computePeriod: template month (Aban 1405, Sat/Mon/Wed)', () {
    final DayRange aban = DayRange.jalaliMonth(1405, 8);
    final List<ScheduleVersion> s = <ScheduleVersion>[
      sched(j(1405, 1, 1), satMonWed, expected: 13),
    ];
    final DayKey afterMonth = j(1405, 9, 1);

    test('13 sessions on exactly the template dates', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: afterMonth,
        schedules: s,
        overrides: const [],
        members: const [],
      );
      expect(r.sessions.map((d) => d.toJalali().day).toList(), <int>[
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
      expect(r.heldSessions, 13);
      expect(r.scheduledClassDays, 13);
      expect(r.closedClassDays, 0);
      expect(r.extraSessions, 0);
      expect(r.remainingPlannedSessions, 0);
      expect(r.expectedSessions, 13);
      expect(r.hasExpectedMismatch, isFalse);
      expect(r.hasDaysWithoutSchedule, isFalse);
      expect(r.classifications.length, 30);
    });

    test('marks, counts and both percentages', () {
      final Set<DayKey> present = <DayKey>{j(1405, 8, 2), j(1405, 8, 4)};
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: afterMonth,
        schedules: s,
        overrides: const [],
        members: <MemberInput>[member(1, present: present)],
      );
      final MemberPeriodResult m = r.members.single;
      expect(m.marks.take(3).toList(), <SessionMark>[
        SessionMark.present,
        SessionMark.present,
        SessionMark.absent,
      ]);
      expect(m.presentCount, 2);
      expect(m.absentCount, 11);
      expect(m.memberRate, closeTo(2 / 13, 1e-12));
      expect(r.templateRate(m), closeTo(2 / 13, 1e-12));
    });

    test('closure: zero absences and not a session; taps kept outside', () {
      final DayKey closedDay = j(1405, 8, 6);
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: afterMonth,
        schedules: s,
        overrides: <DayOverride>[
          DayOverride(day: closedDay, type: DayOverrideType.closed, note: 'x'),
        ],
        members: <MemberInput>[
          member(1, present: <DayKey>{closedDay}),
          member(2),
        ],
      );
      expect(r.heldSessions, 12);
      expect(r.closedClassDays, 1);
      expect(r.scheduledClassDays, 13);
      expect(r.sessions, isNot(contains(closedDay)));
      expect(r.members[0].presentCount, 0);
      expect(r.members[0].presencesOutsideSessions, <DayKey>[closedDay]);
      expect(r.members[1].absentCount, 12);
      expect(r.hasExpectedMismatch, isTrue);
    });

    test('undoing a closure restores the original result exactly', () {
      PeriodResult run(List<DayOverride> o) => AttendanceRules.computePeriod(
        range: aban,
        today: afterMonth,
        schedules: s,
        overrides: o,
        members: <MemberInput>[
          member(1, present: <DayKey>{j(1405, 8, 6)}),
        ],
      );
      final PeriodResult before = run(const []);
      run(<DayOverride>[
        DayOverride(day: j(1405, 8, 6), type: DayOverrideType.closed),
      ]);
      final PeriodResult after = run(const []);
      expect(after.sessions, before.sessions);
      expect(after.members.single.marks, before.members.single.marks);
    });

    test('extra session on a non-class day adds a session', () {
      final DayKey friday = j(1405, 8, 8);
      expect(PersianWeekday.of(friday), PersianWeekday.friday);
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: afterMonth,
        schedules: s,
        overrides: <DayOverride>[
          DayOverride(day: friday, type: DayOverrideType.extraSession),
        ],
        members: <MemberInput>[
          member(1, present: <DayKey>{friday}),
        ],
      );
      expect(r.heldSessions, 14);
      expect(r.extraSessions, 1);
      expect(r.sessions[3], friday); // date order: 2, 4, 6, 8, 9 …
      expect(r.members.single.presentCount, 1);
      expect(r.members.single.presencesOutsideSessions, isEmpty);
    });

    test('tap on a non-class day is not a session and not a presence', () {
      final DayKey sunday = j(1405, 8, 3);
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: afterMonth,
        schedules: s,
        overrides: const [],
        members: <MemberInput>[
          member(1, present: <DayKey>{sunday}),
        ],
      );
      expect(r.heldSessions, 13);
      expect(r.members.single.presentCount, 0);
      expect(r.members.single.presencesOutsideSessions, <DayKey>[sunday]);
    });

    test('overrides outside the range are ignored', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: afterMonth,
        schedules: s,
        overrides: <DayOverride>[
          DayOverride(day: j(1405, 9, 2), type: DayOverrideType.closed),
        ],
        members: const [],
      );
      expect(r.heldSessions, 13);
    });
  });

  group('today rule and future days', () {
    final DayRange aban = DayRange.jalaliMonth(1405, 8);
    final List<ScheduleVersion> s = <ScheduleVersion>[
      sched(j(1405, 1, 1), satMonWed, expected: 13),
    ];

    test('today is never an official session; it is planned', () {
      final DayKey today = j(1405, 8, 6); // Wednesday, a class day
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: today,
        schedules: s,
        overrides: const [],
        members: <MemberInput>[
          member(1, present: <DayKey>{today}),
        ],
      );
      expect(r.sessions.map((d) => d.toJalali().day), <int>[2, 4]);
      expect(r.remainingPlannedSessions, 11);
      expect(r.projectedSessions, 13);
      expect(r.hasExpectedMismatch, isFalse);
      // Today's tap is kept but not yet official.
      expect(r.members.single.presentCount, 0);
      expect(r.members.single.absentCount, 2);
      expect(r.members.single.presencesOutsideSessions, <DayKey>[today]);
    });

    test('next day the same data makes today official', () {
      final DayKey tap = j(1405, 8, 6);
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: j(1405, 8, 7),
        schedules: s,
        overrides: const [],
        members: <MemberInput>[
          member(1, present: <DayKey>{tap}),
        ],
      );
      expect(r.heldSessions, 3);
      expect(r.members.single.presentCount, 1);
    });

    test('future closures reduce planned sessions only', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: j(1405, 8, 1),
        schedules: s,
        overrides: <DayOverride>[
          DayOverride(day: j(1405, 8, 30), type: DayOverrideType.closed),
        ],
        members: <MemberInput>[member(1)],
      );
      expect(r.heldSessions, 0);
      expect(r.remainingPlannedSessions, 12);
      expect(r.members.single.absentCount, 0);
      expect(r.members.single.memberRate, isNull);
      expect(r.templateRate(r.members.single), isNull);
    });
  });

  group('membership', () {
    final DayRange aban = DayRange.jalaliMonth(1405, 8);
    final List<ScheduleVersion> s = <ScheduleVersion>[
      sched(j(1405, 1, 1), satMonWed),
    ];
    final DayKey after = j(1405, 9, 1);

    test('mid-month joiner: no absences before joining', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: after,
        schedules: s,
        overrides: const [],
        members: <MemberInput>[member(1, start: j(1405, 8, 16))],
      );
      final MemberPeriodResult m = r.members.single;
      expect(m.marks.take(6).toSet(), <SessionMark>{SessionMark.notExpected});
      expect(m.absentCount, 7);
      expect(m.memberRate, 0);
    });

    test('mid-month leaver stays, absences only while a member', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: after,
        schedules: s,
        overrides: const [],
        members: <MemberInput>[
          member(1, end: j(1405, 8, 9), present: <DayKey>{j(1405, 8, 2)}),
        ],
      );
      final MemberPeriodResult m = r.members.single;
      expect(m.presentCount, 1);
      expect(m.absentCount, 3);
      expect(m.marks.skip(4).toSet(), <SessionMark>{SessionMark.notExpected});
    });

    test('deactivated then reactivated: two periods', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: after,
        schedules: s,
        overrides: const [],
        members: <MemberInput>[
          member(
            1,
            periods: <MembershipPeriod>[
              MembershipPeriod(start: j(1405, 1, 1), end: j(1405, 8, 4)),
              MembershipPeriod(start: j(1405, 8, 25)),
            ],
          ),
        ],
      );
      expect(r.members.single.absentCount, 2 + 3);
    });

    test('presence outside membership still counts as present', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: after,
        schedules: s,
        overrides: const [],
        members: <MemberInput>[
          member(1, start: j(1405, 8, 16), present: <DayKey>{j(1405, 8, 2)}),
        ],
      );
      expect(r.members.single.marks.first, SessionMark.present);
      expect(r.members.single.presentCount, 1);
    });

    test('MembershipPeriod.covers', () {
      final MembershipPeriod p = MembershipPeriod(
        start: j(1405, 8, 2),
        end: j(1405, 8, 4),
      );
      expect(p.covers(j(1405, 8, 1)), isFalse);
      expect(p.covers(j(1405, 8, 2)), isTrue);
      expect(p.covers(j(1405, 8, 4)), isTrue);
      expect(p.covers(j(1405, 8, 5)), isFalse);
      expect(
        MembershipPeriod(start: j(1405, 8, 2)).covers(j(1410, 1, 1)),
        isTrue,
      );
    });
  });

  group('schedule changes and missing schedule', () {
    final DayRange aban = DayRange.jalaliMonth(1405, 8);

    test('mid-month change applies only from its effective date', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: j(1405, 9, 1),
        schedules: <ScheduleVersion>[
          sched(j(1405, 1, 1), satMonWed),
          sched(
            j(1405, 8, 16),
            WeekdaySet.of(const <PersianWeekday>[PersianWeekday.sunday]),
          ),
        ],
        overrides: const [],
        members: const [],
      );
      // Sat/Mon/Wed before the 16th: 2,4,6,9,11,13. Sundays from 16th: 17,24.
      expect(r.sessions.map((d) => d.toJalali().day), <int>[
        2,
        4,
        6,
        9,
        11,
        13,
        17,
        24,
      ]);
    });

    test('no schedule: no sessions, no absences, flagged', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: j(1405, 9, 1),
        schedules: const [],
        overrides: const [],
        members: <MemberInput>[
          member(1, present: <DayKey>{j(1405, 8, 2)}),
        ],
      );
      expect(r.heldSessions, 0);
      expect(r.hasDaysWithoutSchedule, isTrue);
      expect(r.expectedSessions, isNull);
      expect(r.hasExpectedMismatch, isFalse);
      expect(r.members.single.absentCount, 0);
      expect(r.members.single.presencesOutsideSessions.length, 1);
      expect(r.classifications.values.toSet(), <DayClassification>{
        DayClassification.noSchedule,
      });
    });

    test('schedule starting mid-month flags the earlier days', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: j(1405, 9, 1),
        schedules: <ScheduleVersion>[sched(j(1405, 8, 16), satMonWed)],
        overrides: const [],
        members: const [],
      );
      expect(r.hasDaysWithoutSchedule, isTrue);
      expect(r.heldSessions, 7);
    });

    test('profile with no members and zero-session month', () {
      final PeriodResult r = AttendanceRules.computePeriod(
        range: aban,
        today: j(1405, 9, 1),
        schedules: <ScheduleVersion>[sched(j(1405, 1, 1), WeekdaySet.empty)],
        overrides: const [],
        members: const [],
      );
      expect(r.members, isEmpty);
      expect(r.heldSessions, 0);
    });
  });

  group('determinism and order', () {
    test('identical input gives identical output, member order kept', () {
      final DayRange aban = DayRange.jalaliMonth(1405, 8);
      List<MemberInput> roster() => <MemberInput>[
        member(5, present: <DayKey>{j(1405, 8, 4)}),
        member(2),
        member(9, present: <DayKey>{j(1405, 8, 2), j(1405, 8, 3)}),
      ];
      PeriodResult run() => AttendanceRules.computePeriod(
        range: aban,
        today: j(1405, 9, 1),
        schedules: <ScheduleVersion>[sched(j(1405, 1, 1), satMonWed)],
        overrides: const [],
        members: roster(),
      );
      final PeriodResult a = run();
      for (int i = 0; i < 10; i++) {
        final PeriodResult b = run();
        expect(b.sessions, a.sessions);
        expect(b.members.map((m) => m.userId), <int>[5, 2, 9]);
        for (int k = 0; k < 3; k++) {
          expect(b.members[k].marks, a.members[k].marks);
          expect(
            b.members[k].presencesOutsideSessions,
            a.members[k].presencesOutsideSessions,
          );
        }
      }
    });
  });

  group('plannedSessions preview', () {
    test('counts the month regardless of today, honoring overrides', () {
      final DayRange aban = DayRange.jalaliMonth(1405, 8);
      final List<ScheduleVersion> s = <ScheduleVersion>[
        sched(j(1405, 8, 1), satMonWed),
      ];
      expect(
        AttendanceRules.plannedSessions(range: aban, schedules: s).length,
        13,
      );
      expect(
        AttendanceRules.plannedSessions(
          range: aban,
          schedules: s,
          overrides: <DayOverride>[
            DayOverride(day: j(1405, 8, 2), type: DayOverrideType.closed),
          ],
        ).length,
        12,
      );
    });
  });
}
