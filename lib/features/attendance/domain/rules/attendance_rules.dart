import 'day_key.dart';
import 'persian_weekday.dart';

/// Pure attendance rules: one deterministic source of truth for day
/// classification, sessions, absences and percentages.
///
/// The rules are written down in `docs/ATTENDANCE_RULES.md`. The dashboard,
/// history, reports, statistics and the Excel export must all call
/// [AttendanceRules]; no screen may reimplement this math.
///
/// The service stores nothing and reads no clock. The same inputs always give
/// the same output, so a phone that was off for a week produces exactly the
/// same report as one that stayed on.

/// A class schedule for one profile, effective from [effectiveFrom] until the
/// next version's effective date.
final class ScheduleVersion {
  ScheduleVersion({
    required this.effectiveFrom,
    required this.weekdays,
    required this.expectedSessions,
  });

  final DayKey effectiveFrom;
  final WeekdaySet weekdays;

  /// Planning number entered by the operator (e.g. 12). Never used as a
  /// denominator: it only feeds the mismatch warning.
  final int expectedSessions;
}

enum DayOverrideType {
  /// «تعطیل»: no session, no absences, even on a scheduled class day.
  closed,

  /// «جلسه فوق‌العاده»: a held session on a day that is not a class day.
  extraSession,

  /// Explicitly held as scheduled. Behaves like a scheduled class day; it is
  /// recorded so an override can be undone without losing intent.
  held,
}

final class DayOverride {
  DayOverride({required this.day, required this.type, this.note});

  final DayKey day;
  final DayOverrideType type;
  final String? note;
}

/// Inclusive membership period. [end] `null` means still a member.
final class MembershipPeriod {
  MembershipPeriod({required this.start, this.end})
    : assert(end == null || !end.isBefore(start));

  final DayKey start;
  final DayKey? end;

  bool covers(DayKey day) =>
      !day.isBefore(start) && (end == null || !day.isAfter(end!));
}

enum DayClassification {
  /// Scheduled class day that was not closed (or an explicit `held`).
  classDayHeld,

  /// Closed by the operator. Zero absences.
  closed,

  /// Not a class day under the effective schedule.
  notClassDay,

  /// Extra session on a non-class day.
  extraSession,

  /// No schedule is effective on this day and no override says otherwise.
  noSchedule,
}

extension DayClassificationX on DayClassification {
  /// Whether a session takes place on a day with this classification.
  bool get isSession =>
      this == DayClassification.classDayHeld ||
      this == DayClassification.extraSession;
}

/// Where a day stands relative to "today".
enum DayTiming { past, today, future }

/// One member's input for a period.
final class MemberInput {
  MemberInput({
    required this.userId,
    required this.membership,
    required this.presentDays,
  });

  final int userId;
  final List<MembershipPeriod> membership;

  /// Days with a presence (card tap or manual), in this profile.
  final Set<DayKey> presentDays;

  bool isMemberOn(DayKey day) => membership.any((p) => p.covers(day));
}

/// The mark in one session cell, matching the template's conventions.
enum SessionMark {
  /// `ح`
  present,

  /// `غ`
  absent,

  /// Empty cell: not a member on that day.
  notExpected,
}

final class MemberPeriodResult {
  MemberPeriodResult({
    required this.userId,
    required this.marks,
    required this.presentCount,
    required this.absentCount,
    required this.presencesOutsideSessions,
  });

  final int userId;

  /// One mark per entry of [PeriodResult.sessions], same order.
  final List<SessionMark> marks;
  final int presentCount;
  final int absentCount;

  /// Presences on closed, non-class, no-schedule or future days. Shown in
  /// history only; they never count toward sessions or percentages.
  final List<DayKey> presencesOutsideSessions;

  /// Per-member rate: present / (present + absent). `null` when the member
  /// was expected at no session.
  double? get memberRate {
    final int denominator = presentCount + absentCount;
    return denominator == 0 ? null : presentCount / denominator;
  }
}

final class PeriodResult {
  PeriodResult({
    required this.range,
    required this.today,
    required this.classifications,
    required this.sessions,
    required this.members,
    required this.scheduledClassDays,
    required this.closedClassDays,
    required this.extraSessions,
    required this.remainingPlannedSessions,
    required this.expectedSessions,
    required this.hasDaysWithoutSchedule,
  });

  final DayRange range;
  final DayKey today;

  /// Classification of every day in [range].
  final Map<DayKey, DayClassification> classifications;

  /// Official sessions, in date order: held days that have ended. Today is
  /// never an official session (see the today rule).
  final List<DayKey> sessions;

  final List<MemberPeriodResult> members;

  /// Ended days whose schedule made them class days (held or closed).
  final int scheduledClassDays;

  /// Ended scheduled class days that were closed.
  final int closedClassDays;

  /// Ended extra sessions.
  final int extraSessions;

  /// Today and future days that are planned sessions (labelled "planned").
  final int remainingPlannedSessions;

  /// Configured expected sessions of the schedule effective on the period's
  /// first day, or `null` when there is none.
  final int? expectedSessions;

  /// `true` if any day in the range has no effective schedule.
  final bool hasDaysWithoutSchedule;

  /// Sessions held: the template's `AG1` and the denominator of its
  /// `درصد حضور = مجموع حضور / AG1`.
  int get heldSessions => sessions.length;

  /// Held + still planned, compared with [expectedSessions] for the warning.
  int get projectedSessions => heldSessions + remainingPlannedSessions;

  bool get hasExpectedMismatch =>
      expectedSessions != null && projectedSessions != expectedSessions;

  /// The template's percentage for one member: present / sessions held.
  /// `null` when no session was held (shown as «—»).
  double? templateRate(MemberPeriodResult m) =>
      heldSessions == 0 ? null : m.presentCount / heldSessions;
}

abstract final class AttendanceRules {
  /// The schedule effective on [day]: the latest version whose
  /// `effectiveFrom` ≤ [day].
  static ScheduleVersion? scheduleOn(
    DayKey day,
    List<ScheduleVersion> schedules,
  ) {
    ScheduleVersion? best;
    for (final ScheduleVersion s in schedules) {
      if (s.effectiveFrom.isAfter(day)) continue;
      if (best == null || !s.effectiveFrom.isBefore(best.effectiveFrom)) {
        best = s;
      }
    }
    return best;
  }

  /// Whether [day] is a class day under the schedule alone (ignoring
  /// overrides). `null` when no schedule is effective.
  static bool? isScheduledClassDay(
    DayKey day,
    List<ScheduleVersion> schedules,
  ) {
    final ScheduleVersion? s = scheduleOn(day, schedules);
    if (s == null) return null;
    return s.weekdays.contains(PersianWeekday.of(day));
  }

  static DayClassification classify(
    DayKey day, {
    required List<ScheduleVersion> schedules,
    DayOverride? override,
  }) {
    final bool? scheduled = isScheduledClassDay(day, schedules);
    switch (override?.type) {
      case DayOverrideType.closed:
        return DayClassification.closed;
      case DayOverrideType.extraSession:
        return scheduled == true
            ? DayClassification.classDayHeld
            : DayClassification.extraSession;
      case DayOverrideType.held:
        return scheduled == true
            ? DayClassification.classDayHeld
            : DayClassification.extraSession;
      case null:
        if (scheduled == null) return DayClassification.noSchedule;
        return scheduled
            ? DayClassification.classDayHeld
            : DayClassification.notClassDay;
    }
  }

  static DayTiming timing(DayKey day, DayKey today) {
    final int c = day.compareTo(today);
    if (c < 0) return DayTiming.past;
    if (c == 0) return DayTiming.today;
    return DayTiming.future;
  }

  /// Computes everything for [range] as of [today].
  ///
  /// [overrides] may contain days outside [range]; they are ignored.
  /// Member order is preserved exactly as given (roster order is decided by
  /// the caller and must be stable).
  static PeriodResult computePeriod({
    required DayRange range,
    required DayKey today,
    required List<ScheduleVersion> schedules,
    required List<DayOverride> overrides,
    required List<MemberInput> members,
  }) {
    final Map<DayKey, DayOverride> byDay = <DayKey, DayOverride>{
      for (final DayOverride o in overrides)
        if (range.contains(o.day)) o.day: o,
    };

    final Map<DayKey, DayClassification> classifications =
        <DayKey, DayClassification>{};
    final List<DayKey> sessions = <DayKey>[];
    int scheduledClassDays = 0;
    int closedClassDays = 0;
    int extraSessions = 0;
    int remainingPlanned = 0;
    bool hasDaysWithoutSchedule = false;

    for (final DayKey day in range.days) {
      final DayClassification c = classify(
        day,
        schedules: schedules,
        override: byDay[day],
      );
      classifications[day] = c;
      if (scheduleOn(day, schedules) == null) hasDaysWithoutSchedule = true;

      final DayTiming t = timing(day, today);
      if (t != DayTiming.past) {
        if (c.isSession) remainingPlanned++;
        continue;
      }
      if (isScheduledClassDay(day, schedules) == true) {
        scheduledClassDays++;
        if (c == DayClassification.closed) closedClassDays++;
      }
      if (c == DayClassification.extraSession) extraSessions++;
      if (c.isSession) sessions.add(day);
    }

    final Set<DayKey> sessionSet = sessions.toSet();
    final List<MemberPeriodResult> results = <MemberPeriodResult>[];
    for (final MemberInput m in members) {
      final List<SessionMark> marks = <SessionMark>[];
      int present = 0;
      int absent = 0;
      for (final DayKey s in sessions) {
        if (m.presentDays.contains(s)) {
          // A presence always counts, even outside a membership period:
          // the person was physically there.
          marks.add(SessionMark.present);
          present++;
        } else if (m.isMemberOn(s)) {
          marks.add(SessionMark.absent);
          absent++;
        } else {
          marks.add(SessionMark.notExpected);
        }
      }
      final List<DayKey> outside =
          m.presentDays
              .where((d) => range.contains(d) && !sessionSet.contains(d))
              .toList()
            ..sort();
      results.add(
        MemberPeriodResult(
          userId: m.userId,
          marks: List<SessionMark>.unmodifiable(marks),
          presentCount: present,
          absentCount: absent,
          presencesOutsideSessions: List<DayKey>.unmodifiable(outside),
        ),
      );
    }

    return PeriodResult(
      range: range,
      today: today,
      classifications: Map<DayKey, DayClassification>.unmodifiable(
        classifications,
      ),
      sessions: List<DayKey>.unmodifiable(sessions),
      members: List<MemberPeriodResult>.unmodifiable(results),
      scheduledClassDays: scheduledClassDays,
      closedClassDays: closedClassDays,
      extraSessions: extraSessions,
      remainingPlannedSessions: remainingPlanned,
      expectedSessions: scheduleOn(range.first, schedules)?.expectedSessions,
      hasDaysWithoutSchedule: hasDaysWithoutSchedule,
    );
  }

  /// Planned session days of [range] under [schedules] and [overrides],
  /// regardless of today. Used by the schedule preview
  /// («در ماه جاری، با این روزها، N جلسه برگزار می‌شود»).
  static List<DayKey> plannedSessions({
    required DayRange range,
    required List<ScheduleVersion> schedules,
    List<DayOverride> overrides = const <DayOverride>[],
  }) {
    final Map<DayKey, DayOverride> byDay = <DayKey, DayOverride>{
      for (final DayOverride o in overrides) o.day: o,
    };
    return range.days
        .where(
          (DayKey d) =>
              classify(d, schedules: schedules, override: byDay[d]).isSession,
        )
        .toList(growable: false);
  }
}
