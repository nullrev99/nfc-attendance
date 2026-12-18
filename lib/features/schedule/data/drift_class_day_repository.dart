import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/database/db_error_mapper.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/utils/persian_collation.dart';
import '../../attendance/domain/rules/attendance_rules.dart' as rules;
import '../../attendance/domain/rules/day_key.dart';
import '../../attendance/domain/rules/persian_weekday.dart';
import '../domain/class_day_models.dart';
import '../domain/class_day_repository.dart';
import '../../users/domain/user_entity.dart';

final Provider<ClassDayRepository> classDayRepositoryProvider =
    Provider<ClassDayRepository>((ref) {
      return DriftClassDayRepository(ref.watch(appDatabaseProvider));
    });

/// Maps the rules' override type to the stored text and back.
abstract final class OverrideCodec {
  static String encode(rules.DayOverrideType t) => switch (t) {
    rules.DayOverrideType.closed => 'closed',
    rules.DayOverrideType.extraSession => 'extra',
    rules.DayOverrideType.held => 'held',
  };

  static rules.DayOverrideType decode(String s) => switch (s) {
    'closed' => rules.DayOverrideType.closed,
    'extra' => rules.DayOverrideType.extraSession,
    'held' => rules.DayOverrideType.held,
    _ => throw FormatException('Unknown override type: $s'),
  };
}

final class DriftClassDayRepository implements ClassDayRepository {
  DriftClassDayRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  static const int maxNoteLength = 200;

  // ---------------------------------------------------------------- schedule

  @override
  Stream<ProfileSchedule> watchSchedule(int profileId) {
    return _reloadOn(<TableInfo<Table, dynamic>>[
      _db.scheduleVersions,
      _db.profiles,
      _db.appSettings,
    ], () => _loadSchedule(profileId));
  }

  Future<ProfileSchedule> _loadSchedule(int profileId) async {
    final Profile? p = await (_db.select(
      _db.profiles,
    )..where((t) => t.id.equals(profileId))).getSingleOrNull();
    if (p == null) {
      throw const NotFoundFailure('پروفایل مورد نظر یافت نشد.');
    }
    final List<ScheduleVersion> rows =
        await (_db.select(_db.scheduleVersions)
              ..where((t) => t.profileId.equals(profileId))
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get();
    final AppSetting? legacy =
        await (_db.select(_db.appSettings)
              ..where((t) => t.key.equals(SettingKeys.monthlyTotalSessions)))
            .getSingleOrNull();
    return ProfileSchedule(
      profileId: p.id,
      profileName: p.name,
      versions: rows
          .map(
            (ScheduleVersion r) => StoredScheduleVersion(
              id: r.id,
              createdAt: r.createdAt,
              version: rules.ScheduleVersion(
                effectiveFrom: DayKey.parse(r.effectiveFrom),
                weekdays: WeekdaySet.fromMask(r.weekdaysMask),
                expectedSessions: r.expectedSessions,
              ),
            ),
          )
          .toList(growable: false),
      header: ProfileFormHeader(
        sport: p.sport,
        baseName: p.baseName,
        classHours: p.classHours,
        ageGroup: p.ageGroup,
      ),
      legacyMonthlySessions: int.tryParse(legacy?.value ?? ''),
    );
  }

  @override
  Future<Result<int>> addScheduleVersion({
    required int profileId,
    required DayKey effectiveFrom,
    required WeekdaySet weekdays,
    required int expectedSessions,
  }) {
    final Map<String, String> errors = <String, String>{};
    if (weekdays.isEmpty) {
      errors['weekdays'] = 'دست‌کم یک روز کلاس را انتخاب کنید.';
    }
    if (expectedSessions < 1 || expectedSessions > 31) {
      errors['expectedSessions'] = 'تعداد جلسات باید عددی بین ۱ تا ۳۱ باشد.';
    }
    if (errors.isNotEmpty) {
      return Future<Result<int>>.value(
        Result<int>.failure(
          ValidationFailure(errors, message: errors.values.first),
        ),
      );
    }
    return runGuarded(
      () => _db.transaction(() async {
        final ProfileSchedule before = await _loadSchedule(profileId);
        final rules.ScheduleVersion? old = before.effectiveOn(effectiveFrom);
        final int id = await _db
            .into(_db.scheduleVersions)
            .insert(
              ScheduleVersionsCompanion.insert(
                profileId: profileId,
                effectiveFrom: effectiveFrom.key,
                weekdaysMask: weekdays.mask,
                expectedSessions: expectedSessions,
              ),
            );
        await _audit(
          'schedule.change',
          profileId,
          'schedule',
          '$id',
          before: old == null
              ? null
              : <String, Object?>{
                  'weekdaysMask': old.weekdays.mask,
                  'expectedSessions': old.expectedSessions,
                  'effectiveFrom': old.effectiveFrom.key,
                },
          after: <String, Object?>{
            'weekdaysMask': weekdays.mask,
            'expectedSessions': expectedSessions,
            'effectiveFrom': effectiveFrom.key,
          },
        );
        return id;
      }),
      onError: _mapError,
    );
  }

  @override
  Future<Result<void>> updateFormHeader({
    required int profileId,
    required ProfileFormHeader header,
  }) {
    String? clean(String? v, int max, String key, Map<String, String> e) {
      final String t = (v ?? '').trim();
      if (t.length > max) {
        e[key] = 'حداکثر ${_fa(max)} کاراکتر مجاز است.';
      }
      return t.isEmpty ? null : t;
    }

    final Map<String, String> errors = <String, String>{};
    final String? sport = clean(header.sport, 80, 'sport', errors);
    final String? base = clean(header.baseName, 100, 'baseName', errors);
    final String? hours = clean(header.classHours, 40, 'classHours', errors);
    final String? age = clean(header.ageGroup, 50, 'ageGroup', errors);
    if (errors.isNotEmpty) {
      return Future<Result<void>>.value(
        Result<void>.failure(
          ValidationFailure(errors, message: errors.values.first),
        ),
      );
    }
    return runGuarded(
      () => _db.transaction(() async {
        final Profile? p = await (_db.select(
          _db.profiles,
        )..where((t) => t.id.equals(profileId))).getSingleOrNull();
        if (p == null) {
          throw const NotFoundFailure('پروفایل مورد نظر یافت نشد.');
        }
        await (_db.update(
          _db.profiles,
        )..where((t) => t.id.equals(profileId))).write(
          ProfilesCompanion(
            sport: Value<String?>(sport),
            baseName: Value<String?>(base),
            classHours: Value<String?>(hours),
            ageGroup: Value<String?>(age),
          ),
        );
        await _audit(
          'profile.form_header',
          profileId,
          'profile',
          '$profileId',
          before: <String, Object?>{
            'sport': p.sport,
            'baseName': p.baseName,
            'classHours': p.classHours,
            'ageGroup': p.ageGroup,
          },
          after: <String, Object?>{
            'sport': sport,
            'baseName': base,
            'classHours': hours,
            'ageGroup': age,
          },
        );
      }),
      onError: _mapError,
    );
  }

  // ------------------------------------------------------------ period read

  @override
  Stream<PeriodInputs> watchPeriodInputs(int profileId, DayRange range) {
    return _reloadOn(<TableInfo<Table, dynamic>>[
      _db.scheduleVersions,
      _db.dayOverrides,
      _db.attendanceRecords,
      _db.users,
      _db.membershipPeriods,
      _db.profiles,
    ], () => loadPeriodInputs(profileId, range));
  }

  @override
  Future<PeriodInputs> loadPeriodInputs(int profileId, DayRange range) {
    return _db.transaction(() async {
      final ProfileSchedule schedule = await _loadSchedule(profileId);

      final List<DayOverride> overrides =
          await (_db.select(_db.dayOverrides)..where(
                (t) =>
                    t.profileId.equals(profileId) &
                    t.day.isBetweenValues(range.first.key, range.last.key),
              ))
              .get();

      final List<AttendanceRecord> records =
          await (_db.select(_db.attendanceRecords)
                ..where(
                  (t) =>
                      t.profileId.equals(profileId) &
                      t.dateOnly.isBetweenValues(
                        range.first.key,
                        range.last.key,
                      ),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.id)]))
              .get();

      // Every user of the profile, active or not. The final order is the
      // Persian alphabet, then id (see PersianCollation), applied below.
      final List<User> users =
          await (_db.select(_db.users)
                ..where((t) => t.profileId.equals(profileId))
                ..orderBy([
                  (t) => OrderingTerm.asc(t.fullName),
                  (t) => OrderingTerm.asc(t.id),
                ]))
              .get();
      final List<MembershipPeriod> periods = await (_db.select(
        _db.membershipPeriods,
      )..where((t) => t.profileId.equals(profileId))).get();

      final Map<int, List<rules.MembershipPeriod>> periodsByUser =
          <int, List<rules.MembershipPeriod>>{};
      for (final MembershipPeriod m in periods) {
        periodsByUser
            .putIfAbsent(m.userId, () => <rules.MembershipPeriod>[])
            .add(
              rules.MembershipPeriod(
                start: DayKey.parse(m.startDay),
                end: m.endDay == null ? null : DayKey.parse(m.endDay!),
              ),
            );
      }

      final List<PresenceRecord> presences = records
          .map(
            (AttendanceRecord r) => PresenceRecord(
              id: r.id,
              userId: r.userId,
              day: DayKey.parse(r.dateOnly),
              checkInTime: r.checkInTime,
              isManualEntry: r.isManualEntry,
              note: r.note,
            ),
          )
          .toList(growable: false);
      final Map<int, Set<DayKey>> daysByUser = <int, Set<DayKey>>{};
      for (final PresenceRecord p in presences) {
        daysByUser.putIfAbsent(p.userId, () => <DayKey>{}).add(p.day);
      }

      final List<RosterMember> roster = <RosterMember>[];
      for (final User u in users) {
        final List<rules.MembershipPeriod> m =
            periodsByUser[u.id] ?? const <rules.MembershipPeriod>[];
        final Set<DayKey> days = daysByUser[u.id] ?? const <DayKey>{};
        final bool memberInRange = m.any(
          (rules.MembershipPeriod p) =>
              !p.start.isAfter(range.last) &&
              (p.end == null || !p.end!.isBefore(range.first)),
        );
        // A person belongs to the period if they were a member at some
        // point in it, or tapped in it.
        if (!memberInRange && days.isEmpty) continue;
        roster.add(
          RosterMember(
            userId: u.id,
            fullName: u.fullName,
            isActive: u.isActive,
            membership: m,
            presentDays: days,
            ageGroup: u.ageGroup,
            sport: u.sport,
            createdAt: u.createdAt,
            details: UserFormDetails(
              nationalCode: u.nationalCode,
              birthYear: u.birthYear,
              size: u.size,
              entryYear: u.entryYear,
              isSelected: u.isSelected,
            ),
          ),
        );
      }

      roster.sort((RosterMember a, RosterMember b) {
        final int byName = PersianCollation.compare(a.fullName, b.fullName);
        return byName != 0 ? byName : a.userId.compareTo(b.userId);
      });

      return PeriodInputs(
        schedule: schedule,
        overrides: overrides
            .map(
              (DayOverride o) => rules.DayOverride(
                day: DayKey.parse(o.day),
                type: OverrideCodec.decode(o.type),
                note: o.note,
              ),
            )
            .toList(growable: false),
        roster: roster,
        presences: presences,
      );
    });
  }

  // -------------------------------------------------------------- overrides

  @override
  Future<Result<void>> setDayOverride({
    required int profileId,
    required DayKey day,
    required rules.DayOverrideType type,
    String? note,
  }) {
    final String? cleanNote = _cleanNote(note);
    if (cleanNote != null && cleanNote.length > maxNoteLength) {
      return Future<Result<void>>.value(_noteTooLong());
    }
    return runGuarded(
      () => _db.transaction(() async {
        final DayOverride? old = await _overrideRow(profileId, day);
        if (old == null) {
          await _db
              .into(_db.dayOverrides)
              .insert(
                DayOverridesCompanion.insert(
                  profileId: profileId,
                  day: day.key,
                  type: OverrideCodec.encode(type),
                  note: Value<String?>(cleanNote),
                ),
              );
        } else {
          await (_db.update(
            _db.dayOverrides,
          )..where((t) => t.id.equals(old.id))).write(
            DayOverridesCompanion(
              type: Value<String>(OverrideCodec.encode(type)),
              note: Value<String?>(cleanNote),
              createdAt: Value<DateTime>(_clock()),
            ),
          );
        }
        final int taps = await _countPresences(profileId, day);
        await _audit(
          type == rules.DayOverrideType.closed ? 'day.close' : 'day.override',
          profileId,
          'day',
          day.key,
          before: old == null
              ? null
              : <String, Object?>{'type': old.type, 'note': old.note},
          after: <String, Object?>{
            'type': OverrideCodec.encode(type),
            'note': cleanNote,
            'presencesKept': taps,
          },
        );
      }),
      onError: _mapError,
    );
  }

  @override
  Future<Result<void>> clearDayOverride({
    required int profileId,
    required DayKey day,
  }) {
    return runGuarded(
      () => _db.transaction(() async {
        final DayOverride? old = await _overrideRow(profileId, day);
        if (old == null) {
          throw const NotFoundFailure('برای این روز تغییری ثبت نشده است.');
        }
        await (_db.delete(
          _db.dayOverrides,
        )..where((t) => t.id.equals(old.id))).go();
        await _audit(
          'day.undo',
          profileId,
          'day',
          day.key,
          before: <String, Object?>{'type': old.type, 'note': old.note},
        );
      }),
      onError: _mapError,
    );
  }

  Future<DayOverride?> _overrideRow(int profileId, DayKey day) =>
      (_db.select(_db.dayOverrides)..where(
            (t) => t.profileId.equals(profileId) & t.day.equals(day.key),
          ))
          .getSingleOrNull();

  Future<int> _countPresences(int profileId, DayKey day) async {
    final Expression<int> count = _db.attendanceRecords.id.count();
    final TypedResult row =
        await (_db.selectOnly(_db.attendanceRecords)
              ..addColumns(<Expression<Object>>[count])
              ..where(
                _db.attendanceRecords.profileId.equals(profileId) &
                    _db.attendanceRecords.dateOnly.equals(day.key),
              ))
            .getSingle();
    return row.read(count) ?? 0;
  }

  // ------------------------------------------------------ manual corrections

  @override
  Future<Result<int>> addManualPresence({
    required int profileId,
    required int userId,
    required DayKey day,
    required String reason,
  }) {
    final String? cleanReason = _cleanNote(reason);
    if (cleanReason == null) {
      return Future<Result<int>>.value(
        const Result<int>.failure(
          ValidationFailure(<String, String>{
            'reason': 'علت ثبت دستی را بنویسید.',
          }, message: 'علت ثبت دستی را بنویسید.'),
        ),
      );
    }
    if (cleanReason.length > maxNoteLength) {
      return Future<Result<int>>.value(
        Result<int>.failure(_noteTooLong().failureOrNull!),
      );
    }
    if (day.isAfter(DayKey.fromDateTime(_clock()))) {
      return Future<Result<int>>.value(
        const Result<int>.failure(
          ValidationFailure(<String, String>{
            'day': 'برای روزهای آینده نمی‌توان حضور ثبت کرد.',
          }, message: 'برای روزهای آینده نمی‌توان حضور ثبت کرد.'),
        ),
      );
    }
    return runGuarded(
      () => _db.transaction(() async {
        final User? user = await (_db.select(
          _db.users,
        )..where((t) => t.id.equals(userId))).getSingleOrNull();
        if (user == null || user.profileId != profileId) {
          throw const NotFoundFailure('عضو مورد نظر در این پروفایل یافت نشد.');
        }
        final AttendanceRecord? existing =
            await (_db.select(_db.attendanceRecords)..where(
                  (t) =>
                      t.userId.equals(userId) &
                      t.profileId.equals(profileId) &
                      t.dateOnly.equals(day.key),
                ))
                .getSingleOrNull();
        if (existing != null) {
          throw const DatabaseFailure(
            'برای این عضو در این روز قبلاً حضور ثبت شده است.',
          );
        }
        final DateTime now = _clock();
        final DateTime at = day == DayKey.fromDateTime(now)
            ? now
            : DateTime(day.year, day.month, day.day, 12);
        final int id = await _db
            .into(_db.attendanceRecords)
            .insert(
              AttendanceRecordsCompanion.insert(
                userId: userId,
                profileId: profileId,
                checkInTime: at,
                dateOnly: day.key,
                isManualEntry: const Value<bool>(true),
                note: Value<String?>(cleanReason),
              ),
            );
        await _audit(
          'attendance.manual_add',
          profileId,
          'attendance',
          '$id',
          after: <String, Object?>{
            'userId': userId,
            'day': day.key,
            'reason': cleanReason,
            'source': 'manual',
          },
        );
        return id;
      }),
      onError: _mapError,
    );
  }

  @override
  Future<Result<void>> removePresence({
    required int recordId,
    required String reason,
  }) {
    final String? cleanReason = _cleanNote(reason);
    if (cleanReason == null) {
      return Future<Result<void>>.value(
        const Result<void>.failure(
          ValidationFailure(<String, String>{
            'reason': 'علت حذف حضور را بنویسید.',
          }, message: 'علت حذف حضور را بنویسید.'),
        ),
      );
    }
    return runGuarded(
      () => _db.transaction(() async {
        final AttendanceRecord? r = await (_db.select(
          _db.attendanceRecords,
        )..where((t) => t.id.equals(recordId))).getSingleOrNull();
        if (r == null) {
          throw const NotFoundFailure('رکورد حضور یافت نشد.');
        }
        await (_db.delete(
          _db.attendanceRecords,
        )..where((t) => t.id.equals(recordId))).go();
        await _audit(
          'attendance.remove',
          r.profileId,
          'attendance',
          '$recordId',
          before: <String, Object?>{
            'userId': r.userId,
            'cardId': r.cardId,
            'day': r.dateOnly,
            'checkInTime': r.checkInTime.toIso8601String(),
            'isManualEntry': r.isManualEntry,
            'note': r.note,
          },
          after: <String, Object?>{'reason': cleanReason},
        );
      }),
      onError: _mapError,
    );
  }

  // ------------------------------------------------------------------ audit

  @override
  Stream<List<AuditEntry>> watchAuditLog({int? profileId, int limit = 300}) {
    final SimpleSelectStatement<$AuditLogTable, AuditLogData> q =
        _db.select(_db.auditLog)
          ..orderBy([(t) => OrderingTerm.desc(t.id)])
          ..limit(limit);
    if (profileId != null) {
      q.where((t) => t.profileId.equals(profileId) | t.profileId.isNull());
    }
    return _reloadOn(<TableInfo<Table, dynamic>>[_db.auditLog], () async {
      final List<AuditLogData> rows = await q.get();
      return rows
          .map(
            (AuditLogData r) => AuditEntry(
              id: r.id,
              at: r.at,
              action: r.action,
              entity: r.entity,
              profileId: r.profileId,
              entityId: r.entityId,
              before: r.before,
              after: r.after,
            ),
          )
          .toList(growable: false);
    });
  }

  Future<void> _audit(
    String action,
    int? profileId,
    String entity,
    String? entityId, {
    Map<String, Object?>? before,
    Map<String, Object?>? after,
  }) {
    return _db
        .into(_db.auditLog)
        .insert(
          AuditLogCompanion.insert(
            action: action,
            entity: entity,
            at: Value<DateTime>(_clock()),
            profileId: Value<int?>(profileId),
            entityId: Value<String?>(entityId),
            before: Value<String?>(before == null ? null : jsonEncode(before)),
            after: Value<String?>(after == null ? null : jsonEncode(after)),
          ),
        );
  }

  // ---------------------------------------------------------------- helpers

  static String? _cleanNote(String? note) {
    final String t = (note ?? '').trim();
    return t.isEmpty ? null : t;
  }

  static Result<void> _noteTooLong() => const Result<void>.failure(
    ValidationFailure(<String, String>{
      'note': 'توضیح نمی‌تواند بیشتر از ۲۰۰ کاراکتر باشد.',
    }, message: 'توضیح نمی‌تواند بیشتر از ۲۰۰ کاراکتر باشد.'),
  );

  static String _fa(int n) => n
      .toString()
      .split('')
      .map((String c) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(c)])
      .join();

  static Failure _mapError(Object err, StackTrace st) =>
      err is Failure ? err : mapDatabaseError(err, st);

  /// Emits [load] once, then again after every write to [tables]. Results
  /// are always re-derived from stored facts, never patched.
  Stream<T> _reloadOn<T>(
    List<TableInfo<Table, dynamic>> tables,
    Future<T> Function() load,
  ) async* {
    yield await load();
    await for (final Set<TableUpdate> _ in _db.tableUpdates(
      TableUpdateQuery.onAllTables(tables),
    )) {
      yield await load();
    }
  }
}
