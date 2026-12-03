/// A user-defined tag or sub-tag.
///
/// Lives in `shared/domain` because cards, templates, prayer and stats all
/// refer to tags. It is a plain value object: no Flutter, no Supabase.
class Tag {
  const Tag({
    required this.id,
    required this.name,
    this.parentId,
    this.color,
    this.icon,
    this.isArchived = false,
    this.updatedAt,
  });

  final String id;

  /// `null` means this is a top-level tag.
  final String? parentId;

  final String name;

  /// Hex color in the form `#RRGGBB`, or `null` to inherit from the parent.
  final String? color;

  /// Key of an icon from the app's curated icon set, or `null`.
  final String? icon;

  final bool isArchived;
  final DateTime? updatedAt;

  static const untaggedName = 'Untagged';

  bool get isTopLevel => parentId == null;

  /// Internal neutral fallback tag used when a user creates a card without
  /// picking any tag.
  bool get isSystemUntagged =>
      parentId == null && name.trim().toLowerCase() == 'untagged';

  Tag copyWith({
    String? name,
    String? Function()? parentId,
    String? Function()? color,
    String? Function()? icon,
    bool? isArchived,
  }) {
    return Tag(
      id: id,
      name: name ?? this.name,
      parentId: parentId != null ? parentId() : this.parentId,
      color: color != null ? color() : this.color,
      icon: icon != null ? icon() : this.icon,
      isArchived: isArchived ?? this.isArchived,
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Tag &&
      other.id == id &&
      other.parentId == parentId &&
      other.name == name &&
      other.color == color &&
      other.icon == icon &&
      other.isArchived == isArchived &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, parentId, name, color, icon, isArchived, updatedAt);

  @override
  String toString() => 'Tag($name, id: $id, parent: $parentId)';
}
