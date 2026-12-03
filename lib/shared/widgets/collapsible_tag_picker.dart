import 'package:life_tracker/core/extensions/color_extensions.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/tag_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Sentinel wrapper so the collapsible tag picker sheet can distinguish between
/// "cancelled (popped with `null`)" and "explicitly chose Untagged".
class TagPickerSelection {
  const TagPickerSelection(this.tagId);
  final String? tagId;
}

/// Form field displaying the currently chosen tag (or `Untagged`) that opens a
/// collapsible hierarchical tag picker bottom sheet on tap.
class CollapsibleTagField extends StatelessWidget {
  const CollapsibleTagField({
    super.key,
    required this.allTags,
    required this.selectedTagId,
    required this.onChanged,
    this.label = 'Tag (optional)',
    this.allowUntagged = true,
    this.enabled = true,
    this.includeArchivedId,
  });

  final List<Tag> allTags;
  final String? selectedTagId;
  final ValueChanged<String?> onChanged;
  final String label;
  final bool allowUntagged;
  final bool enabled;
  final String? includeArchivedId;

  Future<void> _openPicker(BuildContext context) async {
    final result = await showCollapsibleTagPickerSheet(
      context,
      allTags: allTags,
      selectedTagId: selectedTagId,
      allowUntagged: allowUntagged,
      includeArchivedId: includeArchivedId,
    );
    if (result != null) {
      onChanged(result.tagId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tree = TagTree(allTags);
    final selectedTag = selectedTagId == null ? null : tree[selectedTagId!];
    final effectiveSelected =
        selectedTag != null && !selectedTag.isSystemUntagged
        ? selectedTag
        : null;
    final accent = effectiveSelected == null
        ? theme.colorScheme.onSurfaceVariant
        : (parseHexColor(tree.effectiveColor(effectiveSelected.id)) ??
              theme.colorScheme.primary);

    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: enabled ? () => _openPicker(context) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: effectiveSelected == null
                    ? theme.colorScheme.surfaceContainerHighest
                    : accent.withValues(alpha: 0.16),
                child: Icon(
                  effectiveSelected == null
                      ? Icons.label_off_outlined
                      : TagVisuals.iconFor(
                          tree.effectiveIcon(effectiveSelected.id),
                        ),
                  size: 15,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  effectiveSelected == null
                      ? (allowUntagged ? 'Untagged' : 'Select a tag')
                      : tree.pathLabel(effectiveSelected.id),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: effectiveSelected == null
                        ? theme.colorScheme.onSurfaceVariant
                        : null,
                    fontWeight: effectiveSelected == null
                        ? FontWeight.normal
                        : FontWeight.w500,
                  ),
                ),
              ),
              if (allowUntagged && effectiveSelected != null && enabled)
                IconButton(
                  tooltip: 'Clear tag',
                  icon: const Icon(Icons.close, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onChanged(null),
                )
              else
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens a modal bottom sheet displaying top-level tags collapsed by default,
/// with expand/collapse chevrons to reveal sub-tags on demand.
Future<TagPickerSelection?> showCollapsibleTagPickerSheet(
  BuildContext context, {
  required List<Tag> allTags,
  String? selectedTagId,
  bool allowUntagged = true,
  String? includeArchivedId,
}) {
  return showModalBottomSheet<TagPickerSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _CollapsibleTagPickerSheet(
      allTags: allTags,
      selectedTagId: selectedTagId,
      allowUntagged: allowUntagged,
      includeArchivedId: includeArchivedId,
    ),
  );
}

class _CollapsibleTagPickerSheet extends StatefulWidget {
  const _CollapsibleTagPickerSheet({
    required this.allTags,
    required this.selectedTagId,
    required this.allowUntagged,
    this.includeArchivedId,
  });

  final List<Tag> allTags;
  final String? selectedTagId;
  final bool allowUntagged;
  final String? includeArchivedId;

  @override
  State<_CollapsibleTagPickerSheet> createState() =>
      _CollapsibleTagPickerSheetState();
}

class _CollapsibleTagPickerSheetState
    extends State<_CollapsibleTagPickerSheet> {
  final Set<String> _expandedIds = {};
  late final TagTree _fullTree;
  late final TagTree _visibleTree;

  @override
  void initState() {
    super.initState();
    _fullTree = TagTree(widget.allTags);
    final visible = [
      for (final t in widget.allTags)
        if (!t.isSystemUntagged &&
            (!t.isArchived || t.id == widget.includeArchivedId))
          t,
    ];
    _visibleTree = TagTree(visible);

    // Keep all roots collapsed by default, except expand ancestors of an
    // already-selected nested sub-tag so the user can see their selection.
    if (widget.selectedTagId != null) {
      final path = _fullTree.pathTo(widget.selectedTagId!);
      for (var i = 0; i < path.length - 1; i++) {
        _expandedIds.add(path[i].id);
      }
    }
  }

  void _toggleExpand(String id) {
    setState(() {
      if (!_expandedIds.remove(id)) {
        _expandedIds.add(id);
      }
    });
  }

  List<TagNode> _visibleNodes() {
    final out = <TagNode>[];
    void walk(List<TagNode> nodes) {
      for (final node in nodes) {
        out.add(node);
        if (node.children.isNotEmpty && _expandedIds.contains(node.tag.id)) {
          walk(node.children);
        }
      }
    }

    walk(_visibleTree.buildForest());
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nodes = _visibleNodes();
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;
    final selectedTag = widget.selectedTagId == null
        ? null
        : _fullTree[widget.selectedTagId!];
    final isCurrentlyUntagged =
        selectedTag == null || selectedTag.isSystemUntagged;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Choose tag', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Tap a tag to select, or expand to pick a sub-tag.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (widget.allowUntagged) ...[
                    _PickerRow(
                      label: 'Untagged',
                      subtitle: 'No tag assigned',
                      icon: Icons.label_off_outlined,
                      accent: theme.colorScheme.onSurfaceVariant,
                      selected: isCurrentlyUntagged,
                      depth: 0,
                      hasChildren: false,
                      isExpanded: false,
                      onSelect: () =>
                          Navigator.of(context)
                              .pop(const TagPickerSelection(null)),
                      onToggleExpand: null,
                    ),
                    const SizedBox(height: 4),
                  ],
                  for (final node in nodes) ...[
                    _PickerRow(
                      label: node.tag.name,
                      subtitle: node.children.isNotEmpty
                          ? '${node.children.length} '
                                '${node.children.length == 1 ? 'sub-tag' : 'sub-tags'}'
                          : null,
                      icon: TagVisuals.iconFor(
                        _fullTree.effectiveIcon(node.tag.id),
                      ),
                      accent:
                          parseHexColor(
                            _fullTree.effectiveColor(node.tag.id),
                          ) ??
                          theme.colorScheme.primary,
                      selected: node.tag.id == widget.selectedTagId,
                      depth: node.depth,
                      hasChildren: node.children.isNotEmpty,
                      isExpanded: _expandedIds.contains(node.tag.id),
                      onSelect: () =>
                          Navigator.of(context)
                              .pop(TagPickerSelection(node.tag.id)),
                      onToggleExpand: node.children.isNotEmpty
                          ? () => _toggleExpand(node.tag.id)
                          : null,
                    ),
                    const SizedBox(height: 4),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.selected,
    required this.depth,
    required this.hasChildren,
    required this.isExpanded,
    required this.onSelect,
    required this.onToggleExpand,
  });

  final String label;
  final String? subtitle;
  final IconData icon;
  final Color accent;
  final bool selected;
  final int depth;
  final bool hasChildren;
  final bool isExpanded;
  final VoidCallback onSelect;
  final VoidCallback? onToggleExpand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final indent = (depth.clamp(0, 4)) * 18.0;

    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Material(
        color: selected
            ? theme.colorScheme.primary.withValues(alpha: 0.14)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onSelect,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary.withValues(alpha: 0.6)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
              ),
            ),
            child: Row(
              children: [
                if (depth > 0)
                  Container(
                    width: 3,
                    height: 24,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                CircleAvatar(
                  radius: 16,
                  backgroundColor: accent.withValues(alpha: 0.16),
                  child: Icon(icon, size: 16, color: accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (selected)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                if (hasChildren)
                  IconButton(
                    tooltip: isExpanded
                        ? 'Collapse $label sub-tags'
                        : 'Expand $label sub-tags',
                    icon: Icon(
                      isExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: onToggleExpand,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
