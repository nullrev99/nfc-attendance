import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/persian_weekday.dart';
import 'package:nfc_attendance/features/schedule/domain/class_day_models.dart';

/// Synthetic data only. Aban 1405, the template's month: Sat/Mon/Wed gives
/// the template's 13 sessions (02, 04, 06, 09, 11, 13, 16, 18, 20, 23, 25,
/// 27, 30).
DayKey j(int d) => DayKey.fromJalali(1405, 8, d);

const List<int> abanSessionDays = <int>[
  2, 4, 6, 9, 11, 13, 16, 18, 20, 23, 25, 27, 30, //
];

final WeekdaySet satMonWed = WeekdaySet.of(<PersianWeekday>[
  PersianWeekday.saturday,
  PersianWeekday.monday,
  PersianWeekday.wednesday,
]);

ProfileSchedule abanSchedule({int expected = 13, bool withSchedule = true}) =>
    ProfileSchedule(
      profileId: 1,
      profileName: 'پایگاه آزمایشی',
      versions: <StoredScheduleVersion>[
        if (withSchedule)
          StoredScheduleVersion(
            id: 1,
            version: ScheduleVersion(
              effectiveFrom: j(1),
              weekdays: satMonWed,
              expectedSessions: expected,
            ),
            createdAt: DateTime(2026, 10, 1),
          ),
      ],
      header: const ProfileFormHeader(
        sport: 'فوتبال',
        baseName: 'پایگاه آزمایشی',
        classHours: '۱۶ تا ۱۸',
        ageGroup: 'زیر ۱۲ سال',
      ),
    );

RosterMember rosterMember(
  int id,
  String name, {
  required Iterable<int> presentOn,
  int startDay = 1,
  int? endDay,
  bool isActive = true,
}) => RosterMember(
  userId: id,
  fullName: name,
  isActive: isActive,
  ageGroup: 'زیر ۱۲ سال',
  sport: 'فوتبال',
  membership: <MembershipPeriod>[
    MembershipPeriod(
      start: j(startDay),
      end: endDay == null ? null : j(endDay),
    ),
  ],
  presentDays: presentOn.map(j).toSet(),
);

/// Four members covering the cases the form must get right.
///
/// * علی: present at every session.
/// * بهار: present at 4 sessions, plus a tap on Friday 1405/08/08 (no class).
/// * پویا: joined on 1405/08/16; present at 3 of the 6 sessions after that.
/// * ژینا: left on 1405/08/13 (inactive now); present at 2 sessions.
PeriodInputs abanInputs({
  List<DayOverride> overrides = const <DayOverride>[],
  bool withSchedule = true,
  int expected = 13,
}) {
  final List<RosterMember> roster = <RosterMember>[
    rosterMember(1, 'علی رضایی', presentOn: abanSessionDays),
    rosterMember(2, 'بهار نیک‌نام', presentOn: <int>[2, 9, 16, 23, 8]),
    rosterMember(3, 'پویا کریمی', presentOn: <int>[16, 20, 27], startDay: 16),
    rosterMember(
      4,
      'ژینا مرادی',
      presentOn: <int>[2, 4],
      endDay: 13,
      isActive: false,
    ),
  ];
  return PeriodInputs(
    schedule: abanSchedule(expected: expected, withSchedule: withSchedule),
    overrides: overrides,
    roster: roster,
    presences: <PresenceRecord>[
      for (final RosterMember m in roster)
        for (final DayKey d in m.presentDays)
          PresenceRecord(
            id: m.userId * 100 + d.toJalali().day,
            userId: m.userId,
            day: d,
            checkInTime: DateTime(d.year, d.month, d.day, 16, 30),
            isManualEntry: false,
          ),
    ],
  );
}

/// A day after Aban ended (1405/09/04).
final DayKey afterAban = DayKey.fromJalali(1405, 9, 4);
