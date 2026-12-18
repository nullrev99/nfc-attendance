import '../../../core/errors/result.dart';
import 'user_entity.dart';

/// Contract for persisting and querying users and their NFC cards.
abstract interface class UsersRepository {
  /// Streams users in [profileId] matching [query] (name, sport, or age group).
  Stream<List<UserWithCards>> watchUsers({
    required int profileId,
    String query = '',
    bool includeInactive = false,
  });

  /// Streams a single user and their cards, or `null` if not found.
  Stream<UserWithCards?> watchUserById(int id);

  /// Fetches a single user and their cards.
  Future<Result<UserWithCards>> getUserById(int id);

  /// Creates a new user, opens their membership period from today, and
  /// returns the generated ID.
  Future<Result<int>> createUser({
    required int profileId,
    required String fullName,
    required String ageGroup,
    required String sport,
    UserFormDetails details = const UserFormDetails(),
  });

  /// Updates an existing user's profile fields.
  Future<Result<void>> updateUser({
    required int id,
    required int profileId,
    required String fullName,
    required String ageGroup,
    required String sport,
    UserFormDetails details = const UserFormDetails(),
  });

  /// Soft-deletes a user (`isActive = false`) without removing history.
  /// Deactivating closes the open membership period today; reactivating
  /// opens a new one from today.
  Future<Result<void>> setUserActive({required int id, required bool isActive});

  /// Assigns an NFC card UID to [userId].
  Future<Result<NfcCardEntity>> assignCard({
    required int userId,
    required String rawUid,
  });

  /// Soft-deletes / deactivates a specific NFC card.
  Future<Result<void>> deactivateCard(int cardId);
}
