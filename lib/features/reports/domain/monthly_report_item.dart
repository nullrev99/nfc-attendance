import 'package:shamsi_date/shamsi_date.dart';

import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../../schedule/domain/class_day_models.dart';
import '../../users/domain/user_entity.dart';

/// Represents a Jalali (Persian) calendar month and resolves its exact
/// Gregorian date boundaries for database queries.
final class JalaliMonth {
  const JalaliMonth({required this.year, required this.month});

  factory JalaliMonth.current() {
    final Jalali now = Jalali.now();
    return JalaliMonth(year: now.year, month: now.month);
  }

  factory JalaliMonth.of(DayKey day) {
    final Jalali j = day.toJalali();
    return JalaliMonth(year: j.year, month: j.month);
  }

  final int year;
  final int month;

  /// First Gregorian calendar day of this Jalali month (inclusive).
  DateTime get startGregorian => Jalali(year, month, 1).toDateTime();

  /// Last Gregorian calendar day of this Jalali month (inclusive).
  DateTime get endGregorianInclusive {
    final int length = Jalali(year, month, 1).monthLength;
    return Jalali(year, month, length).toDateTime();
  }

  DayRange get range => DayRange.jalaliMonth(year, month);

  String get monthName => Jalali(year, month, 1).formatter.mN;

  String get formattedLabel => '$monthName $year';

  /// Suffix used in exported Excel filenames: `YYYY_MM`.
  String get fileSuffix =>
      '${year.toString().padLeft(4, '0')}_${month.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JalaliMonth && year == other.year && month == other.month;

  @override
  int get hashCode => Object.hash(year, month);
}

/// One member's line in the monthly report.
///
/// Every number here comes from [AttendanceRules.computePeriod]; nothing is
/// derived by arithmetic on a configured session count.
final class MonthlyReportItem {
  const MonthlyReportItem({
    required this.user,
    required this.marksBySession,
    required this.presentCount,
    required this.absentCount,
    required this.rate,
    required this.memberRate,
    required this.presencesOutsideSessions,
  });

  final UserEntity user;

  /// One mark per held session, keyed by the session's day.
  final Map<DayKey, SessionMark> marksBySession;

  /// «مجموع حضور»: presences on held sessions.
  final int presentCount;

  /// Absences: held sessions where the member was expected and did not tap.
  final int absentCount;

  /// The template's «درصد»: present ÷ sessions held (0..1), or `null` when
  /// no session has been held yet.
  final double? rate;

  /// present ÷ (present + absent), for members who joined or left mid-month.
  final double? memberRate;

  /// Presences on closed, non-class or no-schedule days (history only).
  final int presencesOutsideSessions;

  SessionMark markOn(DayKey day) =>
      marksBySession[day] ?? SessionMark.notExpected;

  /// Number of held sessions this member was expected at.
  int get expectedSessions => presentCount + absentCount;
}

/// Things the operator must see before trusting or exporting a month.
enum ReportWarning {
  /// No class schedule exists for this profile.
  noSchedule,

  /// Some days of the month fall before the first schedule.
  daysWithoutSchedule,

  /// Held + planned sessions differ from the configured expected count.
  expectedMismatch,

  /// The month has not ended yet; numbers will still change.
  monthInProgress,

  /// No session has been held in this month yet.
  noSessionsYet,
}

/// The whole month for one profile, computed by the attendance rules.
final class MonthlyReport {
  const MonthlyReport({
    required this.month,
    required this.profileId,
    required this.profileName,
    required this.header,
    required this.today,
    required this.sessions,
    required this.items,
    required this.expectedSessions,
    required this.remainingPlannedSessions,
    required this.scheduledClassDays,
    required this.closedClassDays,
    required this.extraSessions,
    required this.warnings,
  });

  /// Builds the report from one consistent read of the month's inputs.
  factory MonthlyReport.build({
    required JalaliMonth month,
    required PeriodInputs inputs,
    required DayKey today,
  }) {
    final DayRange range = month.range;
    final PeriodResult r = inputs.compute(range, today);
    final List<MonthlyReportItem> items = <MonthlyReportItem>[];
    for (int i = 0; i < inputs.roster.length; i++) {
      final RosterMember m = inputs.roster[i];
      final MemberPeriodResult mr = r.members[i];
      assert(mr.userId == m.userId, 'roster and result order must match');
      items.add(
        MonthlyReportItem(
          user: m.toEntity(inputs.schedule.profileId),
          marksBySession: <DayKey, SessionMark>{
            for (int s = 0; s < r.sessions.length; s++)
              r.sessions[s]: mr.marks[s],
          },
          presentCount: mr.presentCount,
          absentCount: mr.absentCount,
          rate: r.templateRate(mr),
          memberRate: mr.memberRate,
          presencesOutsideSessions: mr.presencesOutsideSessions.length,
        ),
      );
    }

    final List<ReportWarning> warnings = <ReportWarning>[
      if (!inputs.schedule.hasSchedule) ReportWarning.noSchedule,
      if (inputs.schedule.hasSchedule && r.hasDaysWithoutSchedule)
        ReportWarning.daysWithoutSchedule,
      if (r.hasExpectedMismatch) ReportWarning.expectedMismatch,
      if (!today.isAfter(range.last)) ReportWarning.monthInProgress,
      if (r.heldSessions == 0) ReportWarning.noSessionsYet,
    ];

    return MonthlyReport(
      month: month,
      profileId: inputs.schedule.profileId,
      profileName: inputs.schedule.profileName,
      header: inputs.schedule.header,
      today: today,
      sessions: List<DayKey>.unmodifiable(r.sessions),
      items: List<MonthlyReportItem>.unmodifiable(items),
      expectedSessions: r.expectedSessions,
      remainingPlannedSessions: r.remainingPlannedSessions,
      scheduledClassDays: r.scheduledClassDays,
      closedClassDays: r.closedClassDays,
      extraSessions: r.extraSessions,
      warnings: List<ReportWarning>.unmodifiable(warnings),
    );
  }

  final JalaliMonth month;
  final int profileId;
  final String profileName;
  final ProfileFormHeader header;
  final DayKey today;

  /// Held sessions in date order: the form's session columns.
  final List<DayKey> sessions;

  /// Members in roster order (Persian alphabetical, then id).
  final List<MonthlyReportItem> items;

  final int? expectedSessions;
  final int remainingPlannedSessions;

  /// Ended days the schedule made class days (held or closed).
  final int scheduledClassDays;
  final int closedClassDays;
  final int extraSessions;
  final List<ReportWarning> warnings;

  /// The form's `AG1`: sessions held.
  int get heldSessions => sessions.length;

  int get projectedSessions => heldSessions + remainingPlannedSessions;

  int get totalPresent =>
      items.fold<int>(0, (int s, MonthlyReportItem e) => s + e.presentCount);

  int get totalAbsent =>
      items.fold<int>(0, (int s, MonthlyReportItem e) => s + e.absentCount);

  /// Group rate: all presences ÷ all expected member-sessions, or `null`.
  double? get groupRate {
    final int denominator = totalPresent + totalAbsent;
    return denominator == 0 ? null : totalPresent / denominator;
  }

  bool get isFinal => !warnings.contains(ReportWarning.monthInProgress);

  /// A copy limited to the members [keep] accepts (e.g. an age group).
  MonthlyReport where(bool Function(MonthlyReportItem) keep) => MonthlyReport(
    month: month,
    profileId: profileId,
    profileName: profileName,
    header: header,
    today: today,
    sessions: sessions,
    items: List<MonthlyReportItem>.unmodifiable(items.where(keep)),
    expectedSessions: expectedSessions,
    remainingPlannedSessions: remainingPlannedSessions,
    scheduledClassDays: scheduledClassDays,
    closedClassDays: closedClassDays,
    extraSessions: extraSessions,
    warnings: warnings,
  );
}
