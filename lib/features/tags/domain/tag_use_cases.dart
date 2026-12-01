import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/tags/domain/tag_repository.dart';
import 'package:life_tracker/features/tags/domain/tag_tree.dart';
import 'package:life_tracker/shared/domain/default_tags.dart';
import 'package:life_tracker/shared/domain/tag.dart';

/// Business rules for tag names and colors, shared by create and update.
abstract final class TagRules {
  static const maxNameLength = 60;
  static final _hexColor = RegExp(r'^#[0-9A-Fa-f]{6}$');

  /// Returns the normalized (trimmed, single-spaced) name or throws.
  static String validateName(String raw) {
    final name = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      throw const ValidationFailure('Tag name cannot be empty.');
    }
    if (name.length > maxNameLength) {
      throw const ValidationFailure(
        'Tag name must be at most $maxNameLength characters.',
      );
    }
    return name;
  }

  static String? validateColor(String? color) {
    if (color == null) return null;
    if (!_hexColor.hasMatch(color)) {
      throw ValidationFailure('Invalid color "$color". Use #RRGGBB.');
    }
    return color.toUpperCase();
  }

  /// Sibling names must be unique (case-insensitive) under the same parent.
  static void ensureUniqueAmongSiblings(
    TagTree tree, {
    required String name,
    required String? parentId,
    String? excludeId,
  }) {
    final clash = tree
        .childrenOf(parentId)
        .any(
          (t) =>
              t.id != excludeId &&
              !t.isArchived &&
              t.name.toLowerCase() == name.toLowerCase(),
        );
    if (clash) {
      throw ValidationFailure('A tag named "$name" already exists here.');
    }
  }
}

class CreateTag {
  const CreateTag(this._repo);
  final TagRepository _repo;

  Future<Tag> call(TagDraft draft, {required List<Tag> existing}) {
    final tree = TagTree(existing);
    final name = TagRules.validateName(draft.name);
    final color = TagRules.validateColor(draft.color);

    if (draft.parentId != null) {
      final parent = tree[draft.parentId!];
      if (parent == null) {
        throw const ValidationFailure('The parent tag no longer exists.');
      }
      if (parent.isArchived) {
        throw const ValidationFailure(
          'Cannot add a sub-tag to an archived tag.',
        );
      }
    }
    TagRules.ensureUniqueAmongSiblings(
      tree,
      name: name,
      parentId: draft.parentId,
    );

    return _repo.createTag(
      TagDraft(
        name: name,
        parentId: draft.parentId,
        color: color,
        icon: draft.icon,
      ),
    );
  }
}

class UpdateTag {
  const UpdateTag(this._repo);
  final TagRepository _repo;

  Future<Tag> call(Tag tag, {required List<Tag> existing}) {
    final tree = TagTree(existing);
    final name = TagRules.validateName(tag.name);
    final color = TagRules.validateColor(tag.color);

    if (!tree.canMoveUnder(tag.id, tag.parentId)) {
      throw const ValidationFailure(
        'A tag cannot be moved under itself or one of its sub-tags.',
      );
    }
    TagRules.ensureUniqueAmongSiblings(
      tree,
      name: name,
      parentId: tag.parentId,
      excludeId: tag.id,
    );

    return _repo.updateTag(tag.copyWith(name: name, color: () => color));
  }
}

/// Archiving a tag also archives its whole subtree; restoring a tag also
/// restores its ancestors, so a restored tag is never hidden under an
/// archived parent.
class SetTagArchived {
  const SetTagArchived(this._repo);
  final TagRepository _repo;

  Future<void> call(
    String tagId, {
    required bool archived,
    required List<Tag> existing,
  }) {
    final tree = TagTree(existing);
    if (tree[tagId] == null) {
      throw const ValidationFailure('Tag not found.');
    }
    final ids = archived
        ? {tagId, ...tree.descendantIdsOf(tagId)}
        : {for (final t in tree.pathTo(tagId)) t.id};
    return _repo.setArchived(ids, archived: archived);
  }
}

class DeleteTag {
  const DeleteTag(this._repo);
  final TagRepository _repo;

  Future<void> call(String tagId) => _repo.deleteTag(tagId);
}

/// Inserts one or more [DefaultTagPreset]s (and their default sub-tags),
/// skipping any preset whose top-level tag name already exists in [existing]
/// (case-insensitive).
class AddDefaultTagPresets {
  const AddDefaultTagPresets(this._repo);
  final TagRepository _repo;

  Future<List<Tag>> call(
    List<DefaultTagPreset> presets, {
    required List<Tag> existing,
  }) async {
    final existingRootNames = {
      for (final t in existing)
        if (t.parentId == null) t.name.trim().toLowerCase(),
    };
    final created = <Tag>[];

    for (final preset in presets) {
      final key = preset.name.trim().toLowerCase();
      if (existingRootNames.contains(key)) continue;

      final root = await _repo.createTag(
        TagDraft(name: preset.name, color: preset.color, icon: preset.icon),
      );
      existingRootNames.add(key);
      created.add(root);

      for (final sub in preset.subTags) {
        final child = await _repo.createTag(
          TagDraft(
            name: sub.name,
            parentId: root.id,
            color: sub.color,
            icon: sub.icon,
          ),
        );
        created.add(child);
      }
    }

    return created;
  }
}
