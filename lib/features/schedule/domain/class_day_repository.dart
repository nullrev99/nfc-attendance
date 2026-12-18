import '../../../core/errors/result.dart';
import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../../attendance/domain/rules/persian_weekday.dart';
import 'class_day_models.dart';

/// One audit-log row, for the read-only audit view.
final class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.at,
    required this.action,
    required this.entity,
    this.profileId,
    this.entityId,
    this.before,
    this.after,
  });

  final int id;
  final DateTime at;
  final String action;
  final String entity;
  final int? profileId;
  final String? entityId;
  final String? before;
  final String? after;
}

/// Schedules, day overrides, manual corrections and the audit log.
///
/// Every write is one transaction together with its audit-log entry.
abstract interface class ClassDayRepository {
  Stream<ProfileSchedule> watchSchedule(int profileId);

  /// Adds a new schedule version. Earlier versions are never edited, so past
  /// reports keep the schedule that was effective on each day.
  Future<Result<int>> addScheduleVersion({
    required int profileId,
    required DayKey effectiveFrom,
    required WeekdaySet weekdays,
    required int expectedSessions,
  });

  Future<Result<void>> updateFormHeader({
    required int profileId,
    required ProfileFormHeader header,
  });

  /// Re-reads all inputs for [range] whenever any relevant table changes.
  Stream<PeriodInputs> watchPeriodInputs(int profileId, DayRange range);

  Future<PeriodInputs> loadPeriodInputs(int profileId, DayRange range);

  /// Sets (or replaces) the override of [day]. Taps on that day are kept.
  Future<Result<void>> setDayOverride({
    required int profileId,
    required DayKey day,
    required DayOverrideType type,
    String? note,
  });

  /// Removes the override of [day], restoring the schedule's classification.
  Future<Result<void>> clearDayOverride({
    required int profileId,
    required DayKey day,
  });

  /// Records a manual presence (no card) with a required reason.
  Future<Result<int>> addManualPresence({
    required int profileId,
    required int userId,
    required DayKey day,
    required String reason,
  });

  /// Removes one presence with a required reason. The full record is kept in
  /// the audit log so the removal can be traced and re-entered.
  Future<Result<void>> removePresence({
    required int recordId,
    required String reason,
  });

  Stream<List<AuditEntry>> watchAuditLog({int? profileId, int limit = 300});
}
