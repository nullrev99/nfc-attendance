import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/utils/card_uid.dart';
import '../data/drift_attendance_repository.dart';
import 'attendance_entity.dart';
import 'attendance_repository.dart';

final Provider<CheckInWithNfcUseCase> checkInWithNfcUseCaseProvider =
    Provider<CheckInWithNfcUseCase>((ref) {
      return CheckInWithNfcUseCase(ref.watch(attendanceRepositoryProvider));
    });

/// Processes a scanned NFC UID and returns a domain [CheckInOutcome].
final class CheckInWithNfcUseCase {
  const CheckInWithNfcUseCase(this._repository);

  final AttendanceRepository _repository;

  Future<Result<CheckInOutcome>> call(
    String rawUid, {
    required int profileId,
    DateTime? now,
  }) async {
    final String? canonical = CardUid.normalize(rawUid);
    if (canonical == null) {
      return const Result<CheckInOutcome>.failure(
        NfcFailure(
          NfcFailureKind.unsupportedTag,
          'شناسه کارت خوانده‌شده معتبر نیست.',
        ),
      );
    }

    return _repository.checkInByCardUid(
      canonical,
      profileId: profileId,
      now: now,
    );
  }
}
