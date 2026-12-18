import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/database/db_error_mapper.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/utils/card_uid.dart';
import '../../../core/utils/persian_collation.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../domain/user_entity.dart';
import '../domain/users_repository.dart';

final Provider<UsersRepository> usersRepositoryProvider =
    Provider<UsersRepository>((ref) {
      return DriftUsersRepository(ref.watch(appDatabaseProvider));
    });

/// Drift-backed implementation of [UsersRepository].
final class DriftUsersRepository implements UsersRepository {
  DriftUsersRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  DayKey get _today => DayKey.fromDateTime(_clock());

  /// Audit snapshot. Never contains the national code itself.
  static String _auditJson(Map<String, Object?> m) => jsonEncode(m);

  Map<String, Object?> _auditOf(
    String fullName,
    String ageGroup,
    String sport,
    UserFormDetails d,
  ) => <String, Object?>{
    'fullName': fullName,
    'ageGroup': ageGroup,
    'sport': sport,
    'hasNationalCode': d.nationalCode != null,
    'birthYear': d.birthYear,
    'size': d.size,
    'entryYear': d.entryYear,
    'isSelected': d.isSelected,
  };

  @override
  Stream<List<UserWithCards>> watchUsers({
    required int profileId,
    String query = '',
    bool includeInactive = false,
  }) {
    final String normalizedQuery = PersianCollation.normalize(query);

    // Sorting and search normalization happen in Dart: SQLite's BINARY
    // collation puts «پ»، «چ»، «ژ» and «گ» after «ی» and cannot fold Arabic
    // «ي»/«ك» into Persian «ی»/«ک», so both are done with [PersianCollation].
    final SimpleSelectStatement<$UsersTable, User> usersStmt = _db.select(
      _db.users,
    )..where(($UsersTable t) => t.profileId.equals(profileId));

    if (!includeInactive) {
      usersStmt.where(($UsersTable t) => t.isActive.equals(true));
    }

    final JoinedSelectStatement<HasResultSet, dynamic> joined = usersStmt.join([
      leftOuterJoin(_db.nfcCards, _db.nfcCards.userId.equalsExp(_db.users.id)),
    ]);

    return joined.watch().map((List<TypedResult> rows) {
      final Map<int, UserEntity> userMap = <int, UserEntity>{};
      final Map<int, List<NfcCardEntity>> cardsMap =
          <int, List<NfcCardEntity>>{};

      for (final TypedResult row in rows) {
        final User u = row.readTable(_db.users);
        userMap.putIfAbsent(u.id, () => _mapUser(u));
        cardsMap.putIfAbsent(u.id, () => <NfcCardEntity>[]);

        final NfcCard? card = row.readTableOrNull(_db.nfcCards);
        if (card != null) {
          cardsMap[u.id]!.add(_mapCard(card));
        }
      }

      final List<UserWithCards> result = <UserWithCards>[];
      for (final MapEntry<int, UserEntity> e in userMap.entries) {
        final UserEntity u = e.value;
        if (normalizedQuery.isNotEmpty &&
            !PersianCollation.contains(u.fullName, normalizedQuery) &&
            !PersianCollation.contains(u.sport, normalizedQuery) &&
            !PersianCollation.contains(u.ageGroup, normalizedQuery)) {
          continue;
        }
        final List<NfcCardEntity> cards = cardsMap[e.key]!
          ..sort((NfcCardEntity a, NfcCardEntity b) {
            if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
            return a.id.compareTo(b.id);
          });
        result.add(
          UserWithCards(
            user: u,
            cards: List<NfcCardEntity>.unmodifiable(cards),
          ),
        );
      }
      result.sort((UserWithCards a, UserWithCards b) {
        final int byName = PersianCollation.compare(
          a.user.fullName,
          b.user.fullName,
        );
        return byName != 0 ? byName : a.user.id.compareTo(b.user.id);
      });
      return List<UserWithCards>.unmodifiable(result);
    });
  }

  @override
  Stream<UserWithCards?> watchUserById(int id) {
    final JoinedSelectStatement<HasResultSet, dynamic> joined =
        (_db.select(_db.users)..where(($UsersTable t) => t.id.equals(id))).join(
          [
            leftOuterJoin(
              _db.nfcCards,
              _db.nfcCards.userId.equalsExp(_db.users.id),
            ),
          ],
        );

    return joined.watch().map((List<TypedResult> rows) {
      if (rows.isEmpty) return null;
      final User u = rows.first.readTable(_db.users);
      final List<NfcCardEntity> cards = rows
          .map((TypedResult r) => r.readTableOrNull(_db.nfcCards))
          .whereType<NfcCard>()
          .map(_mapCard)
          .toList(growable: false);
      return UserWithCards(
        user: _mapUser(u),
        cards: List<NfcCardEntity>.unmodifiable(cards),
      );
    });
  }

  @override
  Future<Result<UserWithCards>> getUserById(int id) {
    return runGuarded(
      () async {
        final User? user = await (_db.select(
          _db.users,
        )..where(($UsersTable t) => t.id.equals(id))).getSingleOrNull();
        if (user == null) {
          throw const NotFoundFailure('کاربر مورد نظر یافت نشد.');
        }

        final List<NfcCard> cards =
            await (_db.select(_db.nfcCards)
                  ..where(($NfcCardsTable t) => t.userId.equals(id))
                  ..orderBy([
                    ($NfcCardsTable t) => OrderingTerm.desc(t.isActive),
                  ]))
                .get();

        return UserWithCards(
          user: _mapUser(user),
          cards: cards.map(_mapCard).toList(growable: false),
        );
      },
      onError: (Object err, StackTrace st) =>
          err is Failure ? err : mapDatabaseError(err, st),
    );
  }

  @override
  Future<Result<int>> createUser({
    required int profileId,
    required String fullName,
    required String ageGroup,
    required String sport,
    UserFormDetails details = const UserFormDetails(),
  }) {
    return runGuarded(
      () => _db.transaction(() async {
        final DayKey today = _today;
        final int id = await _db
            .into(_db.users)
            .insert(
              UsersCompanion.insert(
                profileId: profileId,
                fullName: fullName.trim(),
                ageGroup: ageGroup.trim(),
                sport: sport.trim(),
                nationalCode: Value<String?>(details.nationalCode),
                birthYear: Value<int?>(details.birthYear),
                size: Value<String?>(details.size),
                entryYear: Value<int?>(
                  details.entryYear ?? today.toJalali().year,
                ),
                isSelected: Value<bool>(details.isSelected),
              ),
            );
        await _db
            .into(_db.membershipPeriods)
            .insert(
              MembershipPeriodsCompanion.insert(
                userId: id,
                profileId: profileId,
                startDay: today.key,
              ),
            );
        await _audit(
          'user.create',
          profileId,
          id,
          after: _auditOf(
            fullName.trim(),
            ageGroup.trim(),
            sport.trim(),
            details,
          ),
        );
        return id;
      }),
      onError: (Object err, StackTrace st) =>
          err is Failure ? err : mapDatabaseError(err, st),
    );
  }

  @override
  Future<Result<void>> updateUser({
    required int id,
    required int profileId,
    required String fullName,
    required String ageGroup,
    required String sport,
    UserFormDetails details = const UserFormDetails(),
  }) {
    return runGuarded(
      () => _db.transaction(() async {
        final User? before = await (_db.select(
          _db.users,
        )..where(($UsersTable t) => t.id.equals(id))).getSingleOrNull();
        if (before == null) {
          throw const NotFoundFailure('کاربر مورد نظر برای ویرایش یافت نشد.');
        }
        await (_db.update(
          _db.users,
        )..where(($UsersTable t) => t.id.equals(id))).write(
          UsersCompanion(
            profileId: Value(profileId),
            fullName: Value(fullName.trim()),
            ageGroup: Value(ageGroup.trim()),
            sport: Value(sport.trim()),
            nationalCode: Value<String?>(details.nationalCode),
            birthYear: Value<int?>(details.birthYear),
            size: Value<String?>(details.size),
            entryYear: details.entryYear == null
                ? const Value<int?>.absent()
                : Value<int?>(details.entryYear),
            isSelected: Value<bool>(details.isSelected),
          ),
        );
        await _audit(
          'user.update',
          profileId,
          id,
          before: _auditOf(
            before.fullName,
            before.ageGroup,
            before.sport,
            _detailsOf(before),
          ),
          after: _auditOf(
            fullName.trim(),
            ageGroup.trim(),
            sport.trim(),
            details,
          ),
        );
      }),
      onError: (Object err, StackTrace st) =>
          err is Failure ? err : mapDatabaseError(err, st),
    );
  }

  @override
  Future<Result<void>> setUserActive({
    required int id,
    required bool isActive,
  }) {
    return runGuarded(
      () => _db.transaction(() async {
        final User? user = await (_db.select(
          _db.users,
        )..where(($UsersTable t) => t.id.equals(id))).getSingleOrNull();
        if (user == null) {
          throw const NotFoundFailure('کاربر مورد نظر یافت نشد.');
        }
        if (user.isActive == isActive) return;
        await (_db.update(_db.users)..where(($UsersTable t) => t.id.equals(id)))
            .write(UsersCompanion(isActive: Value(isActive)));

        final DayKey today = _today;
        final MembershipPeriod? open =
            await (_db.select(_db.membershipPeriods)
                  ..where(
                    ($MembershipPeriodsTable m) =>
                        m.userId.equals(id) & m.endDay.isNull(),
                  )
                  ..limit(1))
                .getSingleOrNull();
        if (!isActive && open != null) {
          final DayKey start = DayKey.parse(open.startDay);
          final DayKey end = today.isBefore(start) ? start : today;
          await (_db.update(
            _db.membershipPeriods,
          )..where(($MembershipPeriodsTable m) => m.id.equals(open.id))).write(
            MembershipPeriodsCompanion(endDay: Value<String?>(end.key)),
          );
        } else if (isActive && open == null) {
          await _db
              .into(_db.membershipPeriods)
              .insert(
                MembershipPeriodsCompanion.insert(
                  userId: id,
                  profileId: user.profileId,
                  startDay: today.key,
                ),
              );
        }
        await _audit(
          isActive ? 'user.activate' : 'user.deactivate',
          user.profileId,
          id,
        );
      }),
      onError: (Object err, StackTrace st) =>
          err is Failure ? err : mapDatabaseError(err, st),
    );
  }

  Future<void> _audit(
    String action,
    int profileId,
    int userId, {
    Map<String, Object?>? before,
    Map<String, Object?>? after,
  }) {
    return _db
        .into(_db.auditLog)
        .insert(
          AuditLogCompanion.insert(
            action: action,
            entity: 'user',
            profileId: Value<int?>(profileId),
            entityId: Value<String?>('$userId'),
            before: Value<String?>(before == null ? null : _auditJson(before)),
            after: Value<String?>(after == null ? null : _auditJson(after)),
          ),
        );
  }

  static UserFormDetails _detailsOf(User row) => UserFormDetails(
    nationalCode: row.nationalCode,
    birthYear: row.birthYear,
    size: row.size,
    entryYear: row.entryYear,
    isSelected: row.isSelected,
  );

  @override
  Future<Result<NfcCardEntity>> assignCard({
    required int userId,
    required String rawUid,
  }) {
    return runGuarded(
      () async {
        final String? canonicalUid = CardUid.normalize(rawUid);
        if (canonicalUid == null) {
          throw const ValidationFailure(<String, String>{
            'uid': 'شناسه کارت NFC معتبر نیست.',
          }, message: 'شناسه کارت NFC معتبر نیست.');
        }

        return _db.transaction(() async {
          final User? user = await (_db.select(
            _db.users,
          )..where(($UsersTable t) => t.id.equals(userId))).getSingleOrNull();
          if (user == null) {
            throw const NotFoundFailure('کاربر انتخاب‌شده یافت نشد.');
          }

          final NfcCard? existing =
              await (_db.select(_db.nfcCards)
                    ..where(($NfcCardsTable t) => t.uid.equals(canonicalUid)))
                  .getSingleOrNull();

          if (existing != null) {
            if (existing.userId == userId && !existing.isActive) {
              final NfcCard reactivated =
                  await (_db.update(_db.nfcCards)
                        ..where(($NfcCardsTable t) => t.id.equals(existing.id)))
                      .writeReturning(
                        const NfcCardsCompanion(isActive: Value(true)),
                      )
                      .then((List<NfcCard> rows) => rows.first);
              return _mapCard(reactivated);
            }

            if (existing.userId == userId) {
              throw const DatabaseFailure(
                'این کارت قبلاً به همین کاربر متصل شده است.',
              );
            }

            throw const DatabaseFailure(
              'این کارت قبلاً برای کاربر دیگری ثبت شده است.',
            );
          }

          final NfcCard inserted = await _db
              .into(_db.nfcCards)
              .insertReturning(
                NfcCardsCompanion.insert(uid: canonicalUid, userId: userId),
              );
          return _mapCard(inserted);
        });
      },
      onError: (Object err, StackTrace st) =>
          err is Failure ? err : mapDatabaseError(err, st),
    );
  }

  @override
  Future<Result<void>> deactivateCard(int cardId) {
    return runGuarded(
      () async {
        final int updated =
            await (_db.update(_db.nfcCards)
                  ..where(($NfcCardsTable t) => t.id.equals(cardId)))
                .write(const NfcCardsCompanion(isActive: Value(false)));
        if (updated == 0) {
          throw const NotFoundFailure('کارت مورد نظر یافت نشد.');
        }
      },
      onError: (Object err, StackTrace st) =>
          err is Failure ? err : mapDatabaseError(err, st),
    );
  }

  UserEntity _mapUser(User row) => UserEntity(
    id: row.id,
    profileId: row.profileId,
    fullName: row.fullName,
    ageGroup: row.ageGroup,
    sport: row.sport,
    isActive: row.isActive,
    createdAt: row.createdAt,
    details: _detailsOf(row),
  );

  NfcCardEntity _mapCard(NfcCard row) => NfcCardEntity(
    id: row.id,
    uid: row.uid,
    userId: row.userId,
    isActive: row.isActive,
    createdAt: row.createdAt,
  );
}
