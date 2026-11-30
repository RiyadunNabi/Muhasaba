import 'package:life_tracker/features/tags/domain/tag_repository.dart';
import 'package:life_tracker/shared/domain/tag.dart';

/// Maps between `muhasaba.tags` JSON rows and domain [Tag] objects.
abstract final class TagDto {
  static Tag fromMap(Map<String, dynamic> map) {
    return Tag(
      id: map['id'] as String,
      parentId: map['parent_id'] as String?,
      name: map['name'] as String,
      color: map['color'] as String?,
      icon: map['icon'] as String?,
      isArchived: (map['is_archived'] as bool?) ?? false,
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }

  static Map<String, dynamic> toInsertMap(TagDraft draft) => {
    'name': draft.name,
    'parent_id': draft.parentId,
    'color': draft.color,
    'icon': draft.icon,
  };

  static Map<String, dynamic> toUpdateMap(Tag tag) => {
    'name': tag.name,
    'parent_id': tag.parentId,
    'color': tag.color,
    'icon': tag.icon,
    'is_archived': tag.isArchived,
  };
}
