import 'package:drift/drift.dart';

import '../../constants/app_constants.dart';
import 'users_table.dart';

/// Physical NFC cards assigned to [Users].
///
/// A user may own multiple cards over time. [uid] is always stored in its
/// canonical uppercase separator-free form (see `CardUid.normalize`).
@TableIndex(name: 'idx_nfc_cards_user', columns: {#userId, #isActive})
class NfcCards extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get uid => text()
      .withLength(
        min: AppConstants.minCardUidLength,
        max: AppConstants.maxCardUidLength,
      )
      .unique()();

  IntColumn get userId =>
      integer().references(Users, #id, onDelete: KeyAction.cascade)();

  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}
