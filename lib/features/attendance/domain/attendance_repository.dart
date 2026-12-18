import '../../../core/errors/result.dart';
import 'attendance_entity.dart';

/// Contract for attendance check-ins and dashboard counters.
abstract interface class AttendanceRepository {
  /// Streams live counts of today's check-ins and active users in [profileId].
  /// [todayKey] is the caller's current day (`YYYY-MM-DD`), so the stream
  /// is rebuilt when the day rolls over instead of capturing it once.
  Stream<DashboardStats> watchDashboardStats(
    int profileId, {
    required String todayKey,
  });

  /// Attempts to check in the card owner in [profileId] for the day of [now].
  Future<Result<CheckInOutcome>> checkInByCardUid(
    String rawUid, {
    required int profileId,
    DateTime? now,
  });

  /// Streams a user's recent attendance in [profileId], newest first.
  Stream<List<AttendanceRecordEntity>> watchUserAttendance(
    int userId, {
    required int profileId,
    int limit = 60,
  });

  /// Streams check-ins in [profileId] on the calendar day of [date].
  Stream<List<DailyAttendanceEntry>> watchDailyAttendance(
    DateTime date, {
    required int profileId,
  });

  /// Records a manual check-in in [profileId] for [userId] on [date].
  Future<Result<CheckInOutcome>> recordManualCheckIn({
    required int userId,
    required int profileId,
    DateTime? date,
  });
}
