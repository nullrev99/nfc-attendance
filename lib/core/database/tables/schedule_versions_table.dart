import 'package:drift/drift.dart';

import 'profiles_table.dart';

/// Versioned class schedule of a profile (schema v3).
///
/// A new row is added for every change. The version in force on a day is the
/// one with the latest `effective_from` ≤ that day, so editing the schedule
/// never rewrites earlier reports.
@TableIndex(
  name: 'idx_schedule_profile_from',
  columns: {#profileId, #effectiveFrom},
)
class ScheduleVersions extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();

  /// `YYYY-MM-DD` (Gregorian day key).
  TextColumn get effectiveFrom => text().withLength(min: 10, max: 10)();

  /// 7-bit mask, Saturday = bit 0 … Friday = bit 6.
  IntColumn get weekdaysMask => integer()();

  /// Planned sessions per month (planning only, never a denominator).
  IntColumn get expectedSessions => integer()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<String> get customConstraints => const <String>[
    'CHECK (weekdays_mask BETWEEN 0 AND 127)',
    'CHECK (expected_sessions BETWEEN 0 AND 31)',
  ];
}
