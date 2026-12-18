import 'package:drift/drift.dart';

import 'profiles_table.dart';

/// Per-day override of a profile's schedule (schema v3): `closed`
/// («تعطیل»), `extra` («جلسه فوق‌العاده») or `held`.
///
/// Undo = delete the row. Every change is written to [AuditLog].
class DayOverrides extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();

  /// `YYYY-MM-DD` (Gregorian day key).
  TextColumn get day => text().withLength(min: 10, max: 10)();

  /// `closed` | `extra` | `held`.
  TextColumn get type => text()();

  TextColumn get note => text().withLength(max: 200).nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (type IN ('closed', 'extra', 'held'))",
  ];

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {profileId, day},
  ];
}
