import 'package:life_tracker/shared/domain/tag.dart';

/// Data needed to create a tag. The id and owner are assigned by the backend.
class TagDraft {
  const TagDraft({required this.name, this.parentId, this.color, this.icon});

  final String name;
  final String? parentId;
  final String? color;
  final String? icon;
}

/// Contract for reading and writing tags. The Supabase implementation lives
/// in `data/`; tests use an in-memory fake.
abstract interface class TagRepository {
  /// All tags of the signed-in user (archived ones included when asked).
  Future<List<Tag>> fetchTags({bool includeArchived = false});

  Future<Tag> createTag(TagDraft draft);

  /// Persists name, parent, color, icon and archive flag of [tag].
  Future<Tag> updateTag(Tag tag);

  /// Sets `is_archived` for all [ids] in one request.
  Future<void> setArchived(Iterable<String> ids, {required bool archived});

  /// Permanently deletes the tag. Sub-tags are deleted by the database
  /// (ON DELETE CASCADE). Fails with a ConflictFailure if cards or
  /// templates still use it.
  Future<void> deleteTag(String id);
}
