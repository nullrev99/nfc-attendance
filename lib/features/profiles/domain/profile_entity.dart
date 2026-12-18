/// Domain entity representing an isolated organization branch.
final class ProfileEntity {
  const ProfileEntity({
    required this.id,
    required this.name,
    required this.isActive,
    required this.createdAt,
  });

  final int id;
  final String name;
  final bool isActive;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProfileEntity &&
          id == other.id &&
          name == other.name &&
          isActive == other.isActive &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(id, name, isActive, createdAt);
}
