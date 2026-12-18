import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../../attendance/domain/rules/persian_weekday.dart';
import '../../users/domain/user_entity.dart';

/// Header fields of the monthly form, kept per profile.
final class ProfileFormHeader {
  const ProfileFormHeader({
    this.sport,
    this.baseName,
    this.classHours,
    this.ageGroup,
  });

  /// «رشته»
  final String? sport;

  /// «پایگاه». The export falls back to the profile name when empty.
  final String? baseName;

  /// «ساعت», e.g. `۱۷ الی ۱۸:۳۰`.
  final String? classHours;

  /// «رده سنی»
  final String? ageGroup;
}

/// One stored schedule version, with its database id.
final class StoredScheduleVersion {
  const StoredScheduleVersion({
    required this.id,
    required this.version,
    required this.createdAt,
  });

  final int id;
  final ScheduleVersion version;
  final DateTime createdAt;
}

/// Everything about a profile's schedule.
final class ProfileSchedule {
  const ProfileSchedule({
    required this.profileId,
    required this.profileName,
    required this.versions,
    required this.header,
    this.legacyMonthlySessions,
  });

  final int profileId;
  final String profileName;

  /// Ordered by id ascending (later rows win ties, see the rules).
  final List<StoredScheduleVersion> versions;
  final ProfileFormHeader header;

  /// The old global «تعداد جلسات ماهانه» setting, used only to prefill the
  /// expected-sessions field the first time.
  final int? legacyMonthlySessions;

  List<ScheduleVersion> get rules =>
      versions.map((StoredScheduleVersion v) => v.version).toList();

  bool get hasSchedule => versions.isNotEmpty;

  ScheduleVersion? effectiveOn(DayKey day) =>
      AttendanceRules.scheduleOn(day, rules);
}

/// A member as the period computation needs them, in roster order.
final class RosterMember {
  const RosterMember({
    required this.userId,
    required this.fullName,
    required this.isActive,
    required this.membership,
    required this.presentDays,
    this.ageGroup = '',
    this.sport = '',
    this.createdAt,
    this.details = const UserFormDetails(),
  });

  final int userId;
  final String fullName;
  final bool isActive;
  final String ageGroup;
  final String sport;
  final DateTime? createdAt;
  final UserFormDetails details;

  UserEntity toEntity(int profileId) => UserEntity(
    id: userId,
    profileId: profileId,
    fullName: fullName,
    ageGroup: ageGroup,
    sport: sport,
    isActive: isActive,
    createdAt: createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
    details: details,
  );
  final List<MembershipPeriod> membership;

  /// Days with a presence in the loaded range.
  final Set<DayKey> presentDays;

  MemberInput toInput() => MemberInput(
    userId: userId,
    membership: membership,
    presentDays: presentDays,
  );
}

/// One stored presence (card tap or manual entry).
final class PresenceRecord {
  const PresenceRecord({
    required this.id,
    required this.userId,
    required this.day,
    required this.checkInTime,
    required this.isManualEntry,
    this.note,
  });

  final int id;
  final int userId;
  final DayKey day;
  final DateTime checkInTime;
  final bool isManualEntry;
  final String? note;
}

/// All inputs for a profile over a range, loaded in one read.
final class PeriodInputs {
  const PeriodInputs({
    required this.schedule,
    required this.overrides,
    required this.roster,
    required this.presences,
  });

  final ProfileSchedule schedule;
  final List<DayOverride> overrides;
  final List<RosterMember> roster;
  final List<PresenceRecord> presences;

  PeriodResult compute(DayRange range, DayKey today) =>
      AttendanceRules.computePeriod(
        range: range,
        today: today,
        schedules: schedule.rules,
        overrides: overrides,
        members: roster.map((RosterMember m) => m.toInput()).toList(),
      );

  DayOverride? overrideOn(DayKey day) {
    for (final DayOverride o in overrides) {
      if (o.day == day) return o;
    }
    return null;
  }
}

/// Status of one member on one day, as the day view shows it.
enum MemberDayStatus {
  /// «حاضر»
  present,

  /// «غایب» (only on a session day that has ended).
  absent,

  /// «هنوز کارت نزده» (expected today, no presence yet).
  notYetTapped,

  /// «حاضر (خارج از جلسه)»: a presence on a closed / non-class day.
  presentOutsideSession,

  /// Not a member that day, or no session and no presence.
  notExpected,
}

final class MemberDay {
  const MemberDay({required this.member, required this.status, this.presence});

  final RosterMember member;
  final MemberDayStatus status;
  final PresenceRecord? presence;
}

/// Everything the day view shows for one day.
final class DayView {
  const DayView({
    required this.day,
    required this.weekday,
    required this.classification,
    required this.timing,
    required this.override,
    required this.members,
  });

  final DayKey day;
  final PersianWeekday weekday;
  final DayClassification classification;
  final DayTiming timing;
  final DayOverride? override;
  final List<MemberDay> members;

  int get presentCount => members
      .where(
        (MemberDay m) =>
            m.status == MemberDayStatus.present ||
            m.status == MemberDayStatus.presentOutsideSession,
      )
      .length;

  /// Members expected on this day (session days only).
  int get expectedCount => classification.isSession
      ? members
            .where(
              (MemberDay m) =>
                  m.status == MemberDayStatus.present ||
                  m.member.membership.any(
                    (MembershipPeriod p) => p.covers(day),
                  ),
            )
            .length
      : 0;

  int get absentCount =>
      members.where((MemberDay m) => m.status == MemberDayStatus.absent).length;

  int get notYetCount => members
      .where((MemberDay m) => m.status == MemberDayStatus.notYetTapped)
      .length;
}

/// Builds the [DayView] of [day] from [inputs]. Pure: no clock, no database.
DayView buildDayView(PeriodInputs inputs, DayKey day, DayKey today) {
  final DayOverride? o = inputs.overrideOn(day);
  final DayClassification c = AttendanceRules.classify(
    day,
    schedules: inputs.schedule.rules,
    override: o,
  );
  final DayTiming t = AttendanceRules.timing(day, today);
  final Map<int, PresenceRecord> presenceByUser = <int, PresenceRecord>{
    for (final PresenceRecord p in inputs.presences)
      if (p.day == day) p.userId: p,
  };
  final List<MemberDay> rows = <MemberDay>[];
  for (final RosterMember m in inputs.roster) {
    final PresenceRecord? p = presenceByUser[m.userId];
    final bool member = m.membership.any((MembershipPeriod x) => x.covers(day));
    MemberDayStatus s;
    if (p != null) {
      s = c.isSession
          ? MemberDayStatus.present
          : MemberDayStatus.presentOutsideSession;
    } else if (!c.isSession || !member || t == DayTiming.future) {
      s = MemberDayStatus.notExpected;
    } else if (t == DayTiming.today) {
      s = MemberDayStatus.notYetTapped;
    } else {
      s = MemberDayStatus.absent;
    }
    // Hide people who had nothing to do with this day.
    if (s == MemberDayStatus.notExpected && !member) continue;
    rows.add(MemberDay(member: m, status: s, presence: p));
  }
  return DayView(
    day: day,
    weekday: PersianWeekday.of(day),
    classification: c,
    timing: t,
    override: o,
    members: rows,
  );
}
