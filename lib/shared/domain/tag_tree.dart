import 'package:life_tracker/shared/domain/tag.dart';

/// A tag together with its children, used to display the tag hierarchy.
class TagNode {
  TagNode(this.tag, {required this.depth, List<TagNode>? children})
    : children = children ?? [];

  final Tag tag;
  final int depth;
  final List<TagNode> children;
}

/// Pure tree operations over a flat list of tags (as stored in the database).
///
/// Lives in `shared/domain` because `tags`, `daily_tracker`, `prayer` and
/// `stats` all walk tag hierarchies (e.g. ancestor paths, inherited colors,
/// descendant rollups).
class TagTree {
  TagTree(Iterable<Tag> tags)
    : _byId = {for (final t in tags) t.id: t},
      _childrenOf = _groupChildren(tags);

  final Map<String, Tag> _byId;
  final Map<String?, List<Tag>> _childrenOf;

  static Map<String?, List<Tag>> _groupChildren(Iterable<Tag> tags) {
    final ids = {for (final t in tags) t.id};
    final map = <String?, List<Tag>>{};
    for (final t in tags) {
      // Orphans (parent not in the list, e.g. filtered out) become roots.
      final key = (t.parentId != null && ids.contains(t.parentId))
          ? t.parentId
          : null;
      map.putIfAbsent(key, () => []).add(t);
    }
    for (final list in map.values) {
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    return map;
  }

  Tag? operator [](String id) => _byId[id];

  List<Tag> childrenOf(String? id) => List.unmodifiable(_childrenOf[id] ?? []);

  /// Root nodes with all descendants attached, sorted by name.
  List<TagNode> buildForest() {
    List<TagNode> build(String? parentId, int depth, Set<String> seen) {
      return [
        for (final t in _childrenOf[parentId] ?? const <Tag>[])
          if (seen.add(t.id))
            TagNode(t, depth: depth, children: build(t.id, depth + 1, seen)),
      ];
    }

    return build(null, 0, <String>{});
  }

  /// Depth-first flattened list (useful for pickers and list views).
  List<TagNode> flatten() {
    final out = <TagNode>[];
    void walk(List<TagNode> nodes) {
      for (final n in nodes) {
        out.add(n);
        walk(n.children);
      }
    }

    walk(buildForest());
    return out;
  }

  /// All descendant ids of [id] (not including [id]).
  Set<String> descendantIdsOf(String id) {
    final result = <String>{};
    final stack = [id];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      for (final child in _childrenOf[current] ?? const <Tag>[]) {
        if (result.add(child.id)) stack.add(child.id);
      }
    }
    return result;
  }

  /// Ancestors from the root down to [id], inclusive.
  /// Example: Study › Coding › Algorithms.
  List<Tag> pathTo(String id) {
    final path = <Tag>[];
    final seen = <String>{};
    var current = _byId[id];
    while (current != null && seen.add(current.id)) {
      path.insert(0, current);
      current = current.parentId == null ? null : _byId[current.parentId];
    }
    return path;
  }

  /// Human-readable path such as `Study › Coding › Algorithms`.
  String pathLabel(String id) => pathTo(id).map((t) => t.name).join(' › ');

  /// The top-level tag that [id] belongs to.
  Tag? rootOf(String id) {
    final path = pathTo(id);
    return path.isEmpty ? null : path.first;
  }

  /// The tag's own color, or the nearest ancestor's color.
  String? effectiveColor(String id) {
    for (final t in pathTo(id).reversed) {
      if (t.color != null) return t.color;
    }
    return null;
  }

  /// The tag's own icon key, or the nearest ancestor's icon key.
  ///
  /// Any tag in the `Prayer` hierarchy always resolves to `'mosque'` so Prayer
  /// and all 5 prayer sub-tags display the Prayer icon consistently.
  String? effectiveIcon(String id) {
    final path = pathTo(id);
    if (path.isNotEmpty && path.first.name.trim().toLowerCase() == 'prayer') {
      return 'mosque';
    }
    for (final t in path.reversed) {
      if (t.icon != null && t.icon!.isNotEmpty) return t.icon;
    }
    return null;
  }

  /// Whether [candidateParentId] can become the parent of [tagId]
  /// without creating a cycle.
  bool canMoveUnder(String tagId, String? candidateParentId) {
    if (candidateParentId == null) return true;
    if (candidateParentId == tagId) return false;
    return !descendantIdsOf(tagId).contains(candidateParentId);
  }
}
