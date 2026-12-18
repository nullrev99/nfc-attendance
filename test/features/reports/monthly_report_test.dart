import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/reports/domain/monthly_report_item.dart';
import 'package:nfc_attendance/features/schedule/domain/class_day_models.dart';

import '../../support/aban_fixture.dart';

const JalaliMonth aban = JalaliMonth(year: 1405, month: 8);

MonthlyReport build(PeriodInputs inputs, {DayKey? today}) =>
    MonthlyReport.build(month: aban, inputs: inputs, today: today ?? afterAban);

MonthlyReportItem row(MonthlyReport r, int userId) =>
    r.items.singleWhere((MonthlyReportItem e) => e.user.id == userId);

/// The report must agree with the per-day view (calendar, day detail,
/// dashboard card) for every member on every day of the month.
void expectAgreesWithDayViews(
  MonthlyReport report,
  PeriodInputs inputs,
  DayKey today,
) {
  int present = 0;
  int absent = 0;
  for (final DayKey day in aban.range.days) {
    final DayView v = buildDayView(inputs, day, today);
    final bool isSession = report.sessions.contains(day);
    for (final MemberDay md in v.members) {
      final SessionMark mark = row(report, md.member.userId).markOn(day);
      final MemberDayStatus s = md.status;
      if (isSession) {
        expect(mark, switch (s) {
          MemberDayStatus.present => SessionMark.present,
          MemberDayStatus.absent => SessionMark.absent,
          _ => SessionMark.notExpected,
        }, reason: '${md.member.fullName} on $day');
        if (s == MemberDayStatus.present) present++;
        if (s == MemberDayStatus.absent) absent++;
      } else {
        expect(mark, SessionMark.notExpected, reason: 'non-session $day');
        expect(s, isNot(MemberDayStatus.absent), reason: 'no absence $day');
      }
    }
  }
  expect(report.totalPresent, present);
  expect(report.totalAbsent, absent);
}

void main() {
  group('MonthlyReport on the Aban 1405 fixture', () {
    test('13 sessions, exact marks and counts, no arithmetic absences', () {
      final PeriodInputs inputs = abanInputs();
      final MonthlyReport r = build(inputs);

      expect(r.heldSessions, 13);
      expect(r.sessions, abanSessionDays.map(j).toList());
      expect(r.expectedSessions, 13);
      expect(r.warnings, isEmpty);
      expect(r.isFinal, isTrue);

      // علی
      expect(row(r, 1).presentCount, 13);
      expect(row(r, 1).absentCount, 0);
      expect(row(r, 1).rate, 1.0);
      // بهار: the Friday tap is outside sessions and does not cancel anything.
      expect(row(r, 2).presentCount, 4);
      expect(row(r, 2).absentCount, 9);
      expect(row(r, 2).presencesOutsideSessions, 1);
      expect(row(r, 2).markOn(j(8)), SessionMark.notExpected);
      expect(row(r, 2).rate, closeTo(4 / 13, 1e-12));
      // پویا joined on the 16th: 7 sessions expected, not 13.
      expect(row(r, 3).presentCount, 3);
      expect(row(r, 3).absentCount, 4);
      expect(row(r, 3).expectedSessions, 7);
      expect(row(r, 3).markOn(j(13)), SessionMark.notExpected);
      expect(row(r, 3).markOn(j(18)), SessionMark.absent);
      expect(row(r, 3).rate, closeTo(3 / 13, 1e-12));
      expect(row(r, 3).memberRate, closeTo(3 / 7, 1e-12));
      // ژینا left on the 13th and is inactive, but stays in the month.
      expect(row(r, 4).user.isActive, isFalse);
      expect(row(r, 4).presentCount, 2);
      expect(row(r, 4).absentCount, 4);
      expect(row(r, 4).markOn(j(16)), SessionMark.notExpected);

      expect(r.totalPresent, 22);
      expect(r.totalAbsent, 17);
      expect(r.groupRate, closeTo(22 / 39, 1e-12));
      for (final MonthlyReportItem e in r.items) {
        expect(e.rate!, inInclusiveRange(0, 1));
        expect(e.marksBySession.length, r.heldSessions);
      }
      expectAgreesWithDayViews(r, inputs, afterAban);
    });

    test('a closure removes a session and keeps its taps outside', () {
      final PeriodInputs inputs = abanInputs(
        overrides: <DayOverride>[
          DayOverride(day: j(9), type: DayOverrideType.closed, note: 'مسابقه'),
        ],
      );
      final MonthlyReport r = build(inputs);
      expect(r.heldSessions, 12);
      expect(r.closedClassDays, 1);
      expect(r.sessions, isNot(contains(j(9))));
      expect(row(r, 1).presentCount, 12);
      expect(row(r, 1).presencesOutsideSessions, 1);
      expect(row(r, 2).presentCount, 3);
      expect(row(r, 2).absentCount, 9);
      expect(row(r, 4).absentCount, 3);
      expect(r.warnings, <ReportWarning>[ReportWarning.expectedMismatch]);
      expect(r.projectedSessions, 12);
      expectAgreesWithDayViews(r, inputs, afterAban);
    });

    test('an extra session on a Friday adds a session for members only', () {
      final PeriodInputs inputs = abanInputs(
        overrides: <DayOverride>[
          DayOverride(day: j(8), type: DayOverrideType.extraSession),
        ],
      );
      final MonthlyReport r = build(inputs);
      expect(r.heldSessions, 14);
      expect(r.extraSessions, 1);
      expect(row(r, 2).presentCount, 5);
      expect(row(r, 2).presencesOutsideSessions, 0);
      expect(row(r, 1).absentCount, 1);
      expect(row(r, 3).markOn(j(8)), SessionMark.notExpected);
      expect(row(r, 4).absentCount, 5);
      expectAgreesWithDayViews(r, inputs, afterAban);
    });

    test('mid-month: today is not a session and nobody is absent for it', () {
      final PeriodInputs inputs = abanInputs();
      final MonthlyReport r = build(inputs, today: j(16));
      expect(r.heldSessions, 6);
      expect(r.remainingPlannedSessions, 7);
      expect(r.projectedSessions, 13);
      expect(r.warnings, <ReportWarning>[ReportWarning.monthInProgress]);
      expect(r.isFinal, isFalse);
      expect(row(r, 3).presentCount, 0);
      expect(row(r, 3).absentCount, 0);
      expect(row(r, 3).rate, 0);
      expect(row(r, 1).markOn(j(16)), SessionMark.notExpected);
      expectAgreesWithDayViews(r, inputs, j(16));
    });

    test('no schedule: no sessions, no absences, rates shown as none', () {
      final PeriodInputs inputs = abanInputs(withSchedule: false);
      final MonthlyReport r = build(inputs);
      expect(r.heldSessions, 0);
      expect(r.warnings, contains(ReportWarning.noSchedule));
      expect(r.warnings, contains(ReportWarning.noSessionsYet));
      expect(r.groupRate, isNull);
      for (final MonthlyReportItem e in r.items) {
        expect(e.absentCount, 0);
        expect(e.rate, isNull);
      }
      expect(row(r, 1).presencesOutsideSessions, 13);
    });

    test('age-group filter keeps the month and its sessions', () {
      final MonthlyReport r = build(abanInputs());
      final MonthlyReport none = r.where((MonthlyReportItem e) => false);
      expect(none.items, isEmpty);
      expect(none.heldSessions, 13);
      expect(none.groupRate, isNull);
    });

    test('deterministic: same inputs give the same report', () {
      final MonthlyReport a = build(abanInputs());
      final MonthlyReport b = build(abanInputs());
      expect(
        a.items
            .map(
              (MonthlyReportItem e) => <Object?>[
                e.user.id,
                e.presentCount,
                e.absentCount,
                e.rate,
              ],
            )
            .toList(),
        b.items
            .map(
              (MonthlyReportItem e) => <Object?>[
                e.user.id,
                e.presentCount,
                e.absentCount,
                e.rate,
              ],
            )
            .toList(),
      );
    });
  });
}
