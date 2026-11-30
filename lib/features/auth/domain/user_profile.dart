/// User profile stored in `muhasaba.profiles`.
class UserProfile {
  const UserProfile({
    required this.id,
    this.displayName,
    this.timezone = 'UTC',
    this.preferredDayView = 'list',
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String? displayName;
  final String timezone;
  final String preferredDayView;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  @override
  bool operator ==(Object other) =>
      other is UserProfile &&
      other.id == id &&
      other.displayName == displayName &&
      other.timezone == timezone &&
      other.preferredDayView == preferredDayView &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    displayName,
    timezone,
    preferredDayView,
    createdAt,
    updatedAt,
  );
}
