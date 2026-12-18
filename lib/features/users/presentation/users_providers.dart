import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../attendance/data/drift_attendance_repository.dart';
import '../../attendance/domain/attendance_entity.dart';
import '../../profiles/domain/profile_entity.dart';
import '../../profiles/presentation/profiles_providers.dart';
import '../data/drift_users_repository.dart';
import '../domain/user_entity.dart';
import '../domain/users_use_cases.dart';

/// Current debounced search query for the users list.
final usersSearchQueryProvider = StateProvider<String>((ref) => '');

/// Whether deactivated (soft-deleted) users are shown in the users list.
final usersIncludeInactiveProvider = StateProvider<bool>((ref) => false);

/// Live stream of users filtered by [usersSearchQueryProvider] and
/// [usersIncludeInactiveProvider].
final StreamProvider<List<UserWithCards>> usersListProvider =
    StreamProvider<List<UserWithCards>>((ref) {
      final String query = ref.watch(usersSearchQueryProvider);
      final bool includeInactive = ref.watch(usersIncludeInactiveProvider);
      final AsyncValue<ProfileEntity?> activeProfile = ref.watch(
        activeProfileProvider,
      );

      return activeProfile.when(
        data: (ProfileEntity? profile) {
          if (profile == null) {
            return Stream<List<UserWithCards>>.value(const <UserWithCards>[]);
          }
          return ref
              .watch(usersRepositoryProvider)
              .watchUsers(
                profileId: profile.id,
                query: query,
                includeInactive: includeInactive,
              );
        },
        loading: () =>
            Stream<List<UserWithCards>>.value(const <UserWithCards>[]),
        error: (Object error, StackTrace stackTrace) =>
            Stream<List<UserWithCards>>.error(error, stackTrace),
      );
    });

/// Live stream of a user's recent attendance check-ins.
final userAttendanceHistoryProvider = StreamProvider.autoDispose
    .family<List<AttendanceRecordEntity>, int>((ref, int userId) {
      final AsyncValue<ProfileEntity?> activeProfile = ref.watch(
        activeProfileProvider,
      );
      return activeProfile.when(
        data: (ProfileEntity? profile) {
          if (profile == null) {
            return Stream<List<AttendanceRecordEntity>>.value(
              const <AttendanceRecordEntity>[],
            );
          }
          return ref
              .watch(attendanceRepositoryProvider)
              .watchUserAttendance(userId, profileId: profile.id);
        },
        loading: () => Stream<List<AttendanceRecordEntity>>.value(
          const <AttendanceRecordEntity>[],
        ),
        error: (Object error, StackTrace stackTrace) =>
            Stream<List<AttendanceRecordEntity>>.error(error, stackTrace),
      );
    });

/// Live stream of a single user and their NFC cards.
final userDetailProvider = StreamProvider.autoDispose
    .family<UserWithCards?, int>((ref, int id) {
      return ref.watch(usersRepositoryProvider).watchUserById(id);
    });

/// Async controller for user mutations (save, deactivate, assign/deactivate card).
final userActionsProvider = AsyncNotifierProvider<UserActionsNotifier, void>(
  UserActionsNotifier.new,
);

class UserActionsNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<Result<int>> saveUser({
    int? id,
    required String fullName,
    required String ageGroup,
    required String sport,
    String? nationalCode,
    String? birthYear,
    String? size,
    bool isSelected = false,
    String? pendingCardUid,
  }) async {
    late Result<int> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      final int profileId;
      if (id == null) {
        final ProfileEntity? activeProfile = ref
            .read(activeProfileProvider)
            .value;
        if (activeProfile == null) {
          result = const Result<int>.failure(
            NotFoundFailure('پروفایل فعالی برای ثبت کاربر وجود ندارد.'),
          );
          return;
        }
        profileId = activeProfile.id;
      } else {
        final Result<UserWithCards> existingResult = await ref
            .read(usersRepositoryProvider)
            .getUserById(id);
        if (existingResult case Failed<UserWithCards>(:final Failure failure)) {
          result = Result<int>.failure(failure);
          return;
        }
        profileId = existingResult.valueOrNull!.user.profileId;
      }

      result = await ref
          .read(saveUserUseCaseProvider)
          .call(
            id: id,
            profileId: profileId,
            fullName: fullName,
            ageGroup: ageGroup,
            sport: sport,
            nationalCode: nationalCode,
            birthYear: birthYear,
            size: size,
            isSelected: isSelected,
          );

      if (result case Success<int>(
        value: final int savedUserId,
      ) when pendingCardUid != null && pendingCardUid.isNotEmpty) {
        final Result<NfcCardEntity> cardResult = await ref
            .read(assignNfcCardUseCaseProvider)
            .call(userId: savedUserId, rawUid: pendingCardUid);
        if (cardResult case Failed<NfcCardEntity>(:final failure)) {
          result = Result<int>.failure(failure);
        }
      }
    });
    return result;
  }

  Future<Result<NfcCardEntity>> assignCard({
    required int userId,
    required String rawUid,
  }) async {
    late Result<NfcCardEntity> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref
          .read(assignNfcCardUseCaseProvider)
          .call(userId: userId, rawUid: rawUid);
    });
    return result;
  }

  Future<Result<void>> deactivateCard(int cardId) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref.read(deactivateCardUseCaseProvider).call(cardId);
    });
    return result;
  }

  Future<Result<void>> deactivateUser(int userId) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref.read(deactivateUserUseCaseProvider).call(userId);
    });
    return result;
  }

  Future<Result<void>> reactivateUser(int userId) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref
          .read(usersRepositoryProvider)
          .setUserActive(id: userId, isActive: true);
    });
    return result;
  }

  Future<Result<CheckInOutcome>> recordManualCheckIn(int userId) async {
    late Result<CheckInOutcome> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      final ProfileEntity? activeProfile = ref
          .read(activeProfileProvider)
          .value;
      if (activeProfile == null) {
        result = const Result<CheckInOutcome>.failure(
          NotFoundFailure('پروفایل فعالی برای ثبت حضور وجود ندارد.'),
        );
        return;
      }
      result = await ref
          .read(attendanceRepositoryProvider)
          .recordManualCheckIn(userId: userId, profileId: activeProfile.id);
    });
    return result;
  }
}
