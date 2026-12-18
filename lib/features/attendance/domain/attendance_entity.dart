import '../../../features/users/domain/user_entity.dart';

/// A single persisted attendance check-in record.
final class AttendanceRecordEntity {
  const AttendanceRecordEntity({
    required this.id,
    required this.userId,
    required this.profileId,
    required this.cardId,
    required this.checkInTime,
    required this.dateOnly,
    required this.isManualEntry,
  });

  final int id;
  final int userId;
  final int profileId;
  final int? cardId;
  final DateTime checkInTime;
  final String dateOnly;
  final bool isManualEntry;
}

/// Attendance entry paired with its owning user for daily logs.
final class DailyAttendanceEntry {
  const DailyAttendanceEntry({required this.record, required this.user});

  final AttendanceRecordEntity record;
  final UserEntity user;
}

/// Live summary metrics displayed on the dashboard.
final class DashboardStats {
  const DashboardStats({
    required this.presentTodayCount,
    required this.totalActiveUsersCount,
  });

  final int presentTodayCount;
  final int totalActiveUsersCount;

  static const DashboardStats empty = DashboardStats(
    presentTodayCount: 0,
    totalActiveUsersCount: 0,
  );
}

/// Outcome of scanning an NFC card at the attendance terminal.
sealed class CheckInOutcome {
  const CheckInOutcome();
}

/// Attendance was recorded for the first time today.
final class CheckInSuccess extends CheckInOutcome {
  const CheckInSuccess({
    required this.user,
    required this.checkInTime,
    required this.formattedUid,
  });

  final UserEntity user;
  final DateTime checkInTime;
  final String formattedUid;
}

/// User already checked in today; no duplicate row was written.
final class CheckInAlreadyCheckedIn extends CheckInOutcome {
  const CheckInAlreadyCheckedIn({
    required this.user,
    required this.previousCheckInTime,
  });

  final UserEntity user;
  final DateTime previousCheckInTime;
}

/// The card is registered, but the owning user is soft-deleted/inactive.
final class CheckInUserInactive extends CheckInOutcome {
  const CheckInUserInactive({required this.user});

  final UserEntity user;
}

/// The card itself was deactivated (e.g. lost/replaced).
final class CheckInCardInactive extends CheckInOutcome {
  const CheckInCardInactive({required this.user, required this.formattedUid});

  final UserEntity user;
  final String formattedUid;
}

/// The scanned card belongs to a different attendance profile.
final class CheckInProfileMismatch extends CheckInOutcome {
  const CheckInProfileMismatch({
    required this.user,
    required this.activeProfileId,
  });

  final UserEntity user;
  final int activeProfileId;
}

/// The scanned UID does not belong to any card in the database.
final class CheckInUnknownCard extends CheckInOutcome {
  const CheckInUnknownCard({
    required this.canonicalUid,
    required this.formattedUid,
  });

  final String canonicalUid;
  final String formattedUid;
}
