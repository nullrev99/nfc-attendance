import '../../../core/errors/result.dart';
import 'profile_entity.dart';

/// Contract for isolated attendance profiles and the persisted selection.
abstract interface class ProfilesRepository {
  Stream<List<ProfileEntity>> watchProfiles({bool includeInactive});

  Stream<ProfileEntity?> watchActiveProfile();

  Future<Result<int>> createProfile(String name);

  Future<Result<void>> renameProfile({
    required int profileId,
    required String name,
  });

  Future<Result<void>> setProfileActive({
    required int profileId,
    required bool isActive,
  });

  Future<Result<void>> selectProfile(int profileId);

  Future<Result<void>> deleteProfile(int profileId);
}
