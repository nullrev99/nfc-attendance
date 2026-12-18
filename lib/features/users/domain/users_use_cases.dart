import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/utils/card_uid.dart';
import '../../../core/utils/national_code.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../data/drift_users_repository.dart';
import 'user_entity.dart';
import 'users_repository.dart';

final Provider<SaveUserUseCase> saveUserUseCaseProvider =
    Provider<SaveUserUseCase>((ref) {
      return SaveUserUseCase(ref.watch(usersRepositoryProvider));
    });

final Provider<AssignNfcCardUseCase> assignNfcCardUseCaseProvider =
    Provider<AssignNfcCardUseCase>((ref) {
      return AssignNfcCardUseCase(ref.watch(usersRepositoryProvider));
    });

final Provider<DeactivateUserUseCase> deactivateUserUseCaseProvider =
    Provider<DeactivateUserUseCase>((ref) {
      return DeactivateUserUseCase(ref.watch(usersRepositoryProvider));
    });

final Provider<DeactivateCardUseCase> deactivateCardUseCaseProvider =
    Provider<DeactivateCardUseCase>((ref) {
      return DeactivateCardUseCase(ref.watch(usersRepositoryProvider));
    });

/// Validates and creates or updates a user.
final class SaveUserUseCase {
  const SaveUserUseCase(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final UsersRepository _repository;
  final DateTime Function() _clock;

  /// [nationalCode], [birthYear] and [size] are the raw text of the form's
  /// optional fields (Persian or Latin digits). Empty means "not given".
  Future<Result<int>> call({
    int? id,
    required int profileId,
    required String fullName,
    required String ageGroup,
    required String sport,
    String? nationalCode,
    String? birthYear,
    String? size,
    bool isSelected = false,
  }) async {
    final Map<String, String> errors = <String, String>{};
    final String cleanName = fullName.trim();
    final String cleanAgeGroup = ageGroup.trim();
    final String cleanSport = sport.trim();

    if (cleanName.isEmpty) {
      errors['fullName'] = 'نام و نام خانوادگی الزامی است.';
    } else if (cleanName.length > AppConstants.maxFullNameLength) {
      errors['fullName'] =
          'نام نمی‌تواند بیشتر از ${AppConstants.maxFullNameLength} کاراکتر باشد.';
    }

    if (cleanAgeGroup.isEmpty) {
      errors['ageGroup'] = 'وارد کردن رده سنی یا کادر الزامی است.';
    } else if (cleanAgeGroup.length > AppConstants.maxAgeGroupLength) {
      errors['ageGroup'] =
          'رده سنی یا کادر نمی‌تواند بیشتر از ${AppConstants.maxAgeGroupLength} کاراکتر باشد.';
    }

    if (cleanSport.isEmpty) {
      errors['sport'] = 'وارد کردن رشته ورزشی الزامی است.';
    }

    final String? code = NationalCode.normalize(nationalCode);
    if (code != null && !NationalCode.isValid(code)) {
      errors['nationalCode'] = 'کد ملی معتبر نیست.';
    }

    final int currentYear = DayKey.fromDateTime(_clock()).toJalali().year;
    final String? yearText = NationalCode.normalize(birthYear);
    int? year;
    if (yearText != null) {
      year = int.tryParse(yearText);
      if (year == null || year < 1300 || year > currentYear) {
        errors['birthYear'] = 'سال تولد را به‌صورت چهار رقمی شمسی وارد کنید.';
        year = null;
      }
    }

    final String cleanSize = size?.trim() ?? '';
    if (cleanSize.length > 20) {
      errors['size'] = 'سایز نمی‌تواند بیشتر از ۲۰ کاراکتر باشد.';
    }

    if (errors.isNotEmpty) {
      return Result<int>.failure(ValidationFailure(errors));
    }

    final UserFormDetails details = UserFormDetails(
      nationalCode: code,
      birthYear: year,
      size: cleanSize.isEmpty ? null : cleanSize,
      isSelected: isSelected,
    );

    if (id == null) {
      return _repository.createUser(
        profileId: profileId,
        fullName: cleanName,
        ageGroup: cleanAgeGroup,
        sport: cleanSport,
        details: details,
      );
    }

    final Result<void> updateResult = await _repository.updateUser(
      id: id,
      profileId: profileId,
      fullName: cleanName,
      ageGroup: cleanAgeGroup,
      sport: cleanSport,
      details: details,
    );
    return updateResult.map((_) => id);
  }
}

/// Validates a scanned/entered UID and binds it to an existing user.
final class AssignNfcCardUseCase {
  const AssignNfcCardUseCase(this._repository);

  final UsersRepository _repository;

  Future<Result<NfcCardEntity>> call({
    required int userId,
    required String rawUid,
  }) async {
    final String? canonical = CardUid.normalize(rawUid);
    if (canonical == null) {
      return const Result<NfcCardEntity>.failure(
        ValidationFailure(<String, String>{
          'uid': 'فرمت شناسه کارت NFC معتبر نیست.',
        }, message: 'فرمت شناسه کارت NFC معتبر نیست.'),
      );
    }
    return _repository.assignCard(userId: userId, rawUid: canonical);
  }
}

/// Soft-deletes (deactivates) a user while keeping all attendance history.
final class DeactivateUserUseCase {
  const DeactivateUserUseCase(this._repository);

  final UsersRepository _repository;

  Future<Result<void>> call(int userId) =>
      _repository.setUserActive(id: userId, isActive: false);
}

/// Deactivates a lost or replaced NFC card.
final class DeactivateCardUseCase {
  const DeactivateCardUseCase(this._repository);

  final UsersRepository _repository;

  Future<Result<void>> call(int cardId) => _repository.deactivateCard(cardId);
}
