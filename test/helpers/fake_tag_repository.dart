import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/tags/domain/tag_repository.dart';
import 'package:life_tracker/shared/domain/tag.dart';

/// In-memory [TagRepository] for unit and widget tests.
class FakeTagRepository implements TagRepository {
  FakeTagRepository([List<Tag> initial = const []]) : tags = [...initial];

  final List<Tag> tags;
  int _nextId = 1;

  /// When set, every call throws this failure (to test error states).
  Failure? failWith;

  /// Ids for which delete should fail with a ConflictFailure.
  final Set<String> referencedIds = {};

  void _maybeFail() {
    if (failWith != null) throw failWith!;
  }

  @override
  Future<List<Tag>> fetchTags({bool includeArchived = false}) async {
    _maybeFail();
    return [
      for (final t in tags)
        if (includeArchived || !t.isArchived) t,
    ];
  }

  @override
  Future<Tag> createTag(TagDraft draft) async {
    _maybeFail();
    final tag = Tag(
      id: 'new-${_nextId++}',
      name: draft.name,
      parentId: draft.parentId,
      color: draft.color,
      icon: draft.icon,
    );
    tags.add(tag);
    return tag;
  }

  @override
  Future<Tag> updateTag(Tag tag) async {
    _maybeFail();
    final i = tags.indexWhere((t) => t.id == tag.id);
    if (i < 0) throw const ServerFailure('not found');
    tags[i] = tag;
    return tag;
  }

  @override
  Future<void> setArchived(
    Iterable<String> ids, {
    required bool archived,
  }) async {
    _maybeFail();
    final set = ids.toSet();
    for (var i = 0; i < tags.length; i++) {
      if (set.contains(tags[i].id)) {
        tags[i] = tags[i].copyWith(isArchived: archived);
      }
    }
  }

  @override
  Future<void> deleteTag(String id) async {
    _maybeFail();
    if (referencedIds.contains(id)) {
      throw const ConflictFailure('in use');
    }
    // Mimic ON DELETE CASCADE.
    final doomed = {id};
    var changed = true;
    while (changed) {
      changed = false;
      for (final t in tags) {
        if (t.parentId != null &&
            doomed.contains(t.parentId) &&
            doomed.add(t.id)) {
          changed = true;
        }
      }
    }
    tags.removeWhere((t) => doomed.contains(t.id));
  }
}
