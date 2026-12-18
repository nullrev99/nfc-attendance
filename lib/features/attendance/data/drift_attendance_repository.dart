import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/database/db_error_mapper.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/utils/card_uid.dart';
import '../../../core/utils/date_x.dart';
import '../../users/domain/user_entity.dart';
import '../domain/attendance_entity.dart';
import '../domain/attendance_repository.dart';

final Provider<AttendanceRepository> attendanceRepositoryProvider =
    Provider<AttendanceRepository>((ref) {
      return DriftAttendanceRepository(ref.watch(appDatabaseProvider));
    });

/// Drift-backed implementation of [AttendanceRepository].
final class DriftAttendanceRepository implements AttendanceRepository {
  DriftAttendanceRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<DashboardStats> watchDashboardStats(
    int profileId, {
    required String todayKey,
  }) {
    final Expression<int> presentExpr = _db.attendanceRecords.id.count();
    final Stream<int> presentStream =
        (_db.selectOnly(_db.attendanceRecords)
              ..addColumns([presentExpr])
              ..where(
                _db.attendanceRecords.dateOnly.equals(todayKey) &
                    _db.attendanceRecords.profileId.equals(profileId),
              ))
            .watchSingle()
            .map((TypedResult row) => row.read(presentExpr) ?? 0);

    final Expression<int> usersExpr = _db.users.id.count();
    final Stream<int> usersStream =
        (_db.selectOnly(_db.users)
              ..addColumns([usersExpr])
              ..where(
                _db.users.isActive.equals(true) &
                    _db.users.profileId.equals(profileId),
              ))
            .watchSingle()
            .map((TypedResult row) => row.read(usersExpr) ?? 0);

    return Stream<DashboardStats>.multi((
      MultiStreamController<DashboardStats> c,
    ) {
      int present = 0;
      int users = 0;
      bool hasPresent = false;
      bool hasUsers = false;

      void emitIfReady() {
        if (hasPresent && hasUsers && !c.isClosed) {
          c.add(
            DashboardStats(
              presentTodayCount: present,
              totalActiveUsersCount: users,
            ),
          );
        }
      }

      final StreamSubscription<int> sub1 = presentStream.listen((int value) {
        present = value;
        hasPresent = true;
        emitIfReady();
      }, onError: c.addError);

      final StreamSubscription<int> sub2 = usersStream.listen((int value) {
        users = value;
        hasUsers = true;
        emitIfReady();
      }, onError: c.addError);

      c.onCancel = () async {
        await sub1.cancel();
        await sub2.cancel();
      };
    });
  }

  @override
  Future<Result<CheckInOutcome>> checkInByCardUid(
    String rawUid, {
    required int profileId,
    DateTime? now,
  }) {
    return runGuarded(
      () async {
        final String? canonicalUid = CardUid.normalize(rawUid);
        if (canonicalUid == null) {
          throw const NfcFailure(
            NfcFailureKind.unsupportedTag,
            'شناسه کارت خوانده‌شده معتبر نیست.',
          );
        }

        final String formattedUid = CardUid.format(canonicalUid);
        final DateTime checkInTime = now ?? DateTime.now();
        final String todayKey = toDateOnly(checkInTime);

        return _db.transaction(() async {
          final Profile? activeProfile =
              await (_db.select(_db.profiles)..where(
                    ($ProfilesTable p) =>
                        p.id.equals(profileId) & p.isActive.equals(true),
                  ))
                  .getSingleOrNull();
          if (activeProfile == null) {
            throw const NotFoundFailure('پروفایل فعال یافت نشد.');
          }

          final TypedResult? cardWithUser =
              await (_db.select(
                _db.nfcCards,
              )..where(($NfcCardsTable c) => c.uid.equals(canonicalUid))).join([
                innerJoin(
                  _db.users,
                  _db.users.id.equalsExp(_db.nfcCards.userId),
                ),
              ]).getSingleOrNull();

          if (cardWithUser == null) {
            return CheckInUnknownCard(
              canonicalUid: canonicalUid,
              formattedUid: formattedUid,
            );
          }

          final NfcCard card = cardWithUser.readTable(_db.nfcCards);
          final User userRow = cardWithUser.readTable(_db.users);
          final UserEntity user = _mapUser(userRow);

          if (user.profileId != profileId) {
            return CheckInProfileMismatch(
              user: user,
              activeProfileId: profileId,
            );
          }

          if (!card.isActive) {
            return CheckInCardInactive(user: user, formattedUid: formattedUid);
          }

          if (!user.isActive) {
            return CheckInUserInactive(user: user);
          }

          final AttendanceRecord? existing =
              await (_db.select(_db.attendanceRecords)..where(
                    ($AttendanceRecordsTable a) =>
                        a.userId.equals(user.id) &
                        a.dateOnly.equals(todayKey) &
                        a.profileId.equals(user.profileId),
                  ))
                  .getSingleOrNull();

          if (existing != null) {
            return CheckInAlreadyCheckedIn(
              user: user,
              previousCheckInTime: existing.checkInTime,
            );
          }

          await _db
              .into(_db.attendanceRecords)
              .insert(
                AttendanceRecordsCompanion.insert(
                  userId: user.id,
                  profileId: profileId,
                  cardId: Value<int?>(card.id),
                  checkInTime: checkInTime,
                  dateOnly: todayKey,
                ),
              );

          return CheckInSuccess(
            user: user,
            checkInTime: checkInTime,
            formattedUid: formattedUid,
          );
        });
      },
      onError: (Object err, StackTrace st) =>
          err is Failure ? err : mapDatabaseError(err, st),
    );
  }

  @override
  Stream<List<AttendanceRecordEntity>> watchUserAttendance(
    int userId, {
    required int profileId,
    int limit = 60,
  }) {
    return (_db.select(_db.attendanceRecords)
          ..where(
            ($AttendanceRecordsTable a) =>
                a.userId.equals(userId) & a.profileId.equals(profileId),
          )
          ..orderBy([
            ($AttendanceRecordsTable a) => OrderingTerm.desc(a.checkInTime),
          ])
          ..limit(limit))
        .watch()
        .map(
          (List<AttendanceRecord> rows) =>
              rows.map(_mapRecord).toList(growable: false),
        );
  }

  @override
  Stream<List<DailyAttendanceEntry>> watchDailyAttendance(
    DateTime date, {
    required int profileId,
  }) {
    final String dateKey = toDateOnly(date);
    final JoinedSelectStatement<HasResultSet, dynamic> joined =
        (_db.select(_db.attendanceRecords)
              ..where(
                ($AttendanceRecordsTable a) =>
                    a.dateOnly.equals(dateKey) & a.profileId.equals(profileId),
              )
              ..orderBy([
                ($AttendanceRecordsTable a) => OrderingTerm.desc(a.checkInTime),
              ]))
            .join([
              innerJoin(
                _db.users,
                _db.users.id.equalsExp(_db.attendanceRecords.userId),
              ),
            ]);

    return joined.watch().map((List<TypedResult> rows) {
      return rows
          .map(
            (TypedResult r) => DailyAttendanceEntry(
              record: _mapRecord(r.readTable(_db.attendanceRecords)),
              user: _mapUser(r.readTable(_db.users)),
            ),
          )
          .toList(growable: false);
    });
  }

  @override
  Future<Result<CheckInOutcome>> recordManualCheckIn({
    required int userId,
    required int profileId,
    DateTime? date,
  }) {
    return runGuarded(
      () async {
        final DateTime checkInTime = date ?? DateTime.now();
        final String dateKey = toDateOnly(checkInTime);

        return _db.transaction(() async {
          final Profile? activeProfile =
              await (_db.select(_db.profiles)..where(
                    ($ProfilesTable p) =>
                        p.id.equals(profileId) & p.isActive.equals(true),
                  ))
                  .getSingleOrNull();
          if (activeProfile == null) {
            throw const NotFoundFailure('پروفایل فعال یافت نشد.');
          }

          final User? userRow = await (_db.select(
            _db.users,
          )..where(($UsersTable u) => u.id.equals(userId))).getSingleOrNull();
          if (userRow == null) {
            throw const NotFoundFailure('کاربر مورد نظر یافت نشد.');
          }
          final UserEntity user = _mapUser(userRow);
          if (user.profileId != profileId) {
            return CheckInProfileMismatch(
              user: user,
              activeProfileId: profileId,
            );
          }
          if (!user.isActive) {
            return CheckInUserInactive(user: user);
          }

          final AttendanceRecord? existing =
              await (_db.select(_db.attendanceRecords)..where(
                    ($AttendanceRecordsTable a) =>
                        a.userId.equals(user.id) &
                        a.dateOnly.equals(dateKey) &
                        a.profileId.equals(user.profileId),
                  ))
                  .getSingleOrNull();
          if (existing != null) {
            return CheckInAlreadyCheckedIn(
              user: user,
              previousCheckInTime: existing.checkInTime,
            );
          }

          // Manual attendance never needs an NFC card, and the record keeps
          // cardId = null so deleting a card later never affects it.
          final int recordId = await _db
              .into(_db.attendanceRecords)
              .insert(
                AttendanceRecordsCompanion.insert(
                  userId: user.id,
                  profileId: profileId,
                  cardId: const Value<int?>(null),
                  checkInTime: checkInTime,
                  dateOnly: dateKey,
                  isManualEntry: const Value(true),
                ),
              );

          await _db
              .into(_db.auditLog)
              .insert(
                AuditLogCompanion.insert(
                  at: Value<DateTime>(checkInTime),
                  action: 'attendance.manual_add',
                  entity: 'attendance',
                  profileId: Value<int?>(profileId),
                  entityId: Value<String?>('$recordId'),
                  after: Value<String?>(
                    jsonEncode(<String, Object?>{
                      'userId': user.id,
                      'day': dateKey,
                      'checkInTime': checkInTime.toIso8601String(),
                      'isManualEntry': true,
                      'source': 'manual',
                    }),
                  ),
                ),
              );

          return CheckInSuccess(
            user: user,
            checkInTime: checkInTime,
            formattedUid: '',
          );
        });
      },
      onError: (Object err, StackTrace st) =>
          err is Failure ? err : mapDatabaseError(err, st),
    );
  }

  AttendanceRecordEntity _mapRecord(AttendanceRecord row) =>
      AttendanceRecordEntity(
        id: row.id,
        userId: row.userId,
        profileId: row.profileId,
        cardId: row.cardId,
        checkInTime: row.checkInTime,
        dateOnly: row.dateOnly,
        isManualEntry: row.isManualEntry,
      );

  UserEntity _mapUser(User row) => UserEntity(
    id: row.id,
    profileId: row.profileId,
    fullName: row.fullName,
    ageGroup: row.ageGroup,
    sport: row.sport,
    isActive: row.isActive,
    createdAt: row.createdAt,
    details: UserFormDetails(
      nationalCode: row.nationalCode,
      birthYear: row.birthYear,
      size: row.size,
      entryYear: row.entryYear,
      isSelected: row.isSelected,
    ),
  );
}
