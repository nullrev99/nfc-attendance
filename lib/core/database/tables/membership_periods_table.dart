import 'package:drift/drift.dart';

import 'profiles_table.dart';
import 'users_table.dart';

/// Periods in which a user was a member of their profile (schema v3).
///
/// Absences are counted only inside a period. Deactivating closes the open
/// period; reactivating opens a new one.
@TableIndex(name: 'idx_membership_user', columns: {#userId, #startDay})
class MembershipPeriods extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get userId =>
      integer().references(Users, #id, onDelete: KeyAction.cascade)();

  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();

  /// `YYYY-MM-DD`, inclusive.
  TextColumn get startDay => text().withLength(min: 10, max: 10)();

  /// `YYYY-MM-DD`, inclusive. `null` = still a member.
  TextColumn get endDay => text().withLength(min: 10, max: 10).nullable()();
}
