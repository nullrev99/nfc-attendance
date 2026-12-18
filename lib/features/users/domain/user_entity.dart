/// Optional per-member fields the monthly attendance form needs
/// (schema v3). All values are already validated and normalized.
final class UserFormDetails {
  const UserFormDetails({
    this.nationalCode,
    this.birthYear,
    this.size,
    this.entryYear,
    this.isSelected = false,
  });

  /// 10 ASCII digits with a valid check digit. Sensitive: never log.
  final String? nationalCode;

  /// Jalali birth year («سال تولد»).
  final int? birthYear;

  /// «سایز».
  final String? size;

  /// Jalali entry year («سال ورود»). `null` keeps the stored value.
  final int? entryYear;

  /// «منتخب».
  final bool isSelected;

  @override
  bool operator ==(Object other) =>
      other is UserFormDetails &&
      nationalCode == other.nationalCode &&
      birthYear == other.birthYear &&
      size == other.size &&
      entryYear == other.entryYear &&
      isSelected == other.isSelected;

  @override
  int get hashCode =>
      Object.hash(nationalCode, birthYear, size, entryYear, isSelected);
}

/// Domain entity representing an athlete or organization member.
final class UserEntity {
  const UserEntity({
    required this.id,
    required this.profileId,
    required this.fullName,
    required this.ageGroup,
    required this.sport,
    required this.isActive,
    required this.createdAt,
    this.details = const UserFormDetails(),
  });

  final int id;
  final int profileId;
  final String fullName;
  final String ageGroup;
  final String sport;
  final bool isActive;
  final DateTime createdAt;
  final UserFormDetails details;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserEntity &&
          details == other.details &&
          id == other.id &&
          profileId == other.profileId &&
          fullName == other.fullName &&
          ageGroup == other.ageGroup &&
          sport == other.sport &&
          isActive == other.isActive &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    profileId,
    fullName,
    ageGroup,
    sport,
    isActive,
    createdAt,
  );
}

/// Domain entity representing a physical NFC card assigned to a [UserEntity].
final class NfcCardEntity {
  const NfcCardEntity({
    required this.id,
    required this.uid,
    required this.userId,
    required this.isActive,
    required this.createdAt,
  });

  final int id;
  final String uid;
  final int userId;
  final bool isActive;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NfcCardEntity &&
          id == other.id &&
          uid == other.uid &&
          userId == other.userId &&
          isActive == other.isActive &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(id, uid, userId, isActive, createdAt);
}

/// Aggregate view of a user together with all their assigned NFC cards.
final class UserWithCards {
  const UserWithCards({required this.user, required this.cards});

  final UserEntity user;
  final List<NfcCardEntity> cards;

  int get activeCardCount =>
      cards.where((NfcCardEntity c) => c.isActive).length;
}
