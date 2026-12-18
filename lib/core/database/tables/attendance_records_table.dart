import 'package:drift/drift.dart';

import 'nfc_cards_table.dart';
import 'profiles_table.dart';
import 'users_table.dart';

/// Daily check-in log entries.
///
/// A user can be checked in once per calendar day within each profile, even
/// under rapid double-taps.
@TableIndex(name: 'idx_attendance_date_only', columns: {#dateOnly})
@TableIndex(
  name: 'idx_attendance_profile_date',
  columns: {#profileId, #dateOnly},
)
class AttendanceRecords extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get userId =>
      integer().references(Users, #id, onDelete: KeyAction.cascade)();

  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();

  /// Card used for the tap. `null` for manual entries (schema v3). Deleting a
  /// card never deletes attendance history.
  IntColumn get cardId => integer().nullable().references(
    NfcCards,
    #id,
    onDelete: KeyAction.setNull,
  )();

  DateTimeColumn get checkInTime => dateTime()();

  /// Local calendar date in `YYYY-MM-DD` format for fast range queries.
  TextColumn get dateOnly => text().withLength(min: 10, max: 10)();

  BoolColumn get isManualEntry =>
      boolean().withDefault(const Constant(false))();

  /// Optional reason for a manual entry or correction (schema v3).
  TextColumn get note => text().withLength(max: 200).nullable()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, dateOnly, profileId},
  ];
}
