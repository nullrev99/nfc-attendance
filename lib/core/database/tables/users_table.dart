import 'package:drift/drift.dart';

import '../../constants/app_constants.dart';
import 'profiles_table.dart';

/// Registered athletes / organization members.
///
/// Users are never hard-deleted so historical attendance reports remain intact
/// ([isActive] acts as a soft-delete flag).
@TableIndex(name: 'idx_users_active_name', columns: {#isActive, #fullName})
@TableIndex(
  name: 'idx_users_profile_active_name',
  columns: {#profileId, #isActive, #fullName},
)
class Users extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();

  TextColumn get fullName =>
      text().withLength(min: 1, max: AppConstants.maxFullNameLength)();

  TextColumn get ageGroup =>
      text().withLength(min: 1, max: AppConstants.maxAgeGroupLength)();

  TextColumn get sport => text().withLength(min: 1, max: 80)();

  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  // ---- Schema v3: fields the monthly form needs (all optional) ----

  /// Iranian national code (کد ملی), 10 ASCII digits, validated on input.
  ///
  /// Sensitive. Stored only in the app-private database, masked in the UI,
  /// never logged, and written only to the form's hidden column C.
  /// See docs/SECURITY_NOTES.md.
  TextColumn get nationalCode =>
      text().withLength(min: 10, max: 10).nullable()();

  /// Jalali birth year (سال تولد), e.g. 1392.
  IntColumn get birthYear => integer().nullable()();

  /// Uniform size (سایز), free text such as `M` or `۳۸`.
  TextColumn get size => text().withLength(min: 1, max: 20).nullable()();

  /// Jalali entry year (سال ورود). Defaults to the year of registration.
  IntColumn get entryYear => integer().nullable()();

  /// «منتخب» flag from the form.
  BoolColumn get isSelected => boolean().withDefault(const Constant(false))();
}
