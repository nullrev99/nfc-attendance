import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/result.dart';
import '../data/drift_profiles_repository.dart';
import '../domain/profile_entity.dart';

/// All profiles, including disabled ones, for management.
final StreamProvider<List<ProfileEntity>> profilesProvider =
    StreamProvider<List<ProfileEntity>>((ref) {
      return ref
          .watch(profilesRepositoryProvider)
          .watchProfiles(includeInactive: true);
    });

/// Persisted active profile with automatic recovery to a valid fallback.
final StreamProvider<ProfileEntity?> activeProfileProvider =
    StreamProvider<ProfileEntity?>((ref) {
      return ref.watch(profilesRepositoryProvider).watchActiveProfile();
    });

/// Coordinates profile mutations and exposes progress to the UI.
final profileActionsProvider =
    AsyncNotifierProvider<ProfileActionsNotifier, void>(
      ProfileActionsNotifier.new,
    );

class ProfileActionsNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<Result<int>> createProfile(String name) async {
    late Result<int> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref.read(profilesRepositoryProvider).createProfile(name);
    });
    return result;
  }

  Future<Result<void>> renameProfile({
    required int profileId,
    required String name,
  }) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref
          .read(profilesRepositoryProvider)
          .renameProfile(profileId: profileId, name: name);
    });
    return result;
  }

  Future<Result<void>> setProfileActive({
    required int profileId,
    required bool isActive,
  }) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref
          .read(profilesRepositoryProvider)
          .setProfileActive(profileId: profileId, isActive: isActive);
    });
    return result;
  }

  Future<Result<void>> selectProfile(int profileId) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref
          .read(profilesRepositoryProvider)
          .selectProfile(profileId);
    });
    return result;
  }

  Future<Result<void>> deleteProfile(int profileId) async {
    late Result<void> result;
    state = const AsyncLoading<void>();
    state = await AsyncValue.guard(() async {
      result = await ref
          .read(profilesRepositoryProvider)
          .deleteProfile(profileId);
    });
    return result;
  }
}
