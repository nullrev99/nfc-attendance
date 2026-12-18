import 'package:drift/drift.dart';

/// Append-only log of every manual edit, closure and setting change
/// (schema v3). Rows are never updated or deleted by the app.
@TableIndex(name: 'idx_audit_at', columns: {#at})
class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();

  DateTimeColumn get at => dateTime().withDefault(currentDateAndTime)();

  /// Machine-readable action, e.g. `attendance.manual_add`, `day.close`.
  TextColumn get action => text().withLength(min: 1, max: 64)();

  /// Profile the action belongs to, if any. Not a foreign key: the log must
  /// outlive deleted rows.
  IntColumn get profileId => integer().nullable()();

  /// Entity type and id, e.g. `attendance` / `42`.
  TextColumn get entity => text().withLength(min: 1, max: 32)();
  TextColumn get entityId => text().withLength(max: 64).nullable()();

  /// JSON snapshots. Never contain the national code or secrets.
  TextColumn get before => text().nullable()();
  TextColumn get after => text().nullable()();
}
