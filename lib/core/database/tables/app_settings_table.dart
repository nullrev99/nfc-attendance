import 'package:drift/drift.dart';

/// Runtime-editable application settings stored as key-value pairs.
class AppSettings extends Table {
  TextColumn get key => text().withLength(min: 1, max: 64)();

  TextColumn get value => text()();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
