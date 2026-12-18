import 'package:drift/drift.dart';

import '../../constants/app_constants.dart';

/// An isolated organization branch managed under the same installation.
@TableIndex(name: 'idx_profiles_active_name', columns: {#isActive, #name})
class Profiles extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name =>
      text().withLength(min: 1, max: AppConstants.maxProfileNameLength)();

  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  // ---- Schema v3: monthly form header (all optional) ----

  /// «رشته» (sport) shown in B2.
  TextColumn get sport => text().withLength(min: 1, max: 80).nullable()();

  /// «پایگاه» (base) shown in D2:F2. Falls back to the profile name.
  TextColumn get baseName => text().withLength(min: 1, max: 100).nullable()();

  /// «ساعت» (class hours) shown in I2:N2, e.g. `۱۷ الی ۱۸:۳۰`.
  TextColumn get classHours => text().withLength(min: 1, max: 40).nullable()();

  /// «رده سنی» shown in T2:X2.
  TextColumn get ageGroup => text().withLength(min: 1, max: 50).nullable()();
}
