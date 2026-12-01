import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/extensions/color_extensions.dart';
import 'package:life_tracker/features/tags/domain/tag_tree.dart';
import 'package:life_tracker/features/tags/presentation/providers/tag_providers.dart';
import 'package:life_tracker/features/tags/presentation/widgets/tag_form_sheet.dart';
import 'package:life_tracker/shared/domain/default_tags.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:life_tracker/shared/widgets/settings_action_button.dart';
import 'package:life_tracker/shared/widgets/tag_icons.dart';
import 'package:material_ui/material_ui.dart';

class TagsScreen extends ConsumerStatefulWidget {
  const TagsScreen({super.key});

  @override
  ConsumerState<TagsScreen> createState() => _TagsScreenState();
}

class _TagsScreenState extends ConsumerState<TagsScreen> {
  final Set<String> _expandedIds = {};
  bool _addingPresets = false;
  bool? _presetsExpandedOverride;

  void _toggleExpanded(String tagId) {
    setState(() {
      if (!_expandedIds.remove(tagId)) {
        _expandedIds.add(tagId);
      }
    });
  }

  Future<void> _addDefaultPresets(
    BuildContext context,
    List<DefaultTagPreset> presets, {
    String? singleName,
  }) async {
    if (_addingPresets || presets.isEmpty) return;
    setState(() => _addingPresets = true);
    try {
      final created = await ref
          .read(tagsControllerProvider.notifier)
          .addDefaultPresets(presets);
      if (!context.mounted) return;
      final rootCount = created.where((t) => t.parentId == null).length;
      final subCount = created.length - rootCount;
      final String message;
      if (created.isEmpty) {
        message = 'Those default tags already exist.';
      } else if (singleName != null) {
        message = subCount > 0
            ? 'Added "$singleName" with $subCount sub-tags'
            : 'Added "$singleName"';
      } else {
        message = 'Added $rootCount default ${rootCount == 1 ? 'tag' : 'tags'}';
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    } finally {
      if (mounted) setState(() => _addingPresets = false);
    }
  }

  List<TagNode> _visibleNodes(TagTree tree) {
    final out = <TagNode>[];
    void walk(List<TagNode> nodes) {
      for (final node in nodes) {
        out.add(node);
        if (node.children.isNotEmpty && _expandedIds.contains(node.tag.id)) {
          walk(node.children);
        }
      }
    }

    walk(tree.buildForest());
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final tagsAsync = ref.watch(tagsControllerProvider);
    final showArchived = ref.watch(showArchivedTagsProvider);
    final allTags = tagsAsync.value ?? const <Tag>[];
    final archivedCount = allTags.where((t) => t.isArchived).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tags'),
        actions: [
          if (archivedCount > 0 || showArchived)
            IconButton(
              tooltip: showArchived ? 'Hide archived' : 'Show archived',
              icon: Icon(
                showArchived
                    ? Icons.inventory_2_rounded
                    : Icons.inventory_2_outlined,
              ),
              onPressed: () =>
                  ref.read(showArchivedTagsProvider.notifier).toggle(),
            ),
          const SettingsActionButton(),
        ],
      ),
      floatingActionButton: tagsAsync.hasValue
          ? FloatingActionButton.extended(
              heroTag: 'tags_fab',
              onPressed: () => showTagFormSheet(context, allTags: allTags),
              icon: const Icon(Icons.add),
              label: const Text('New tag'),
            )
          : null,
      body: tagsAsync.when(
        loading: () => const LoadingView(label: 'Loading tags…'),
        error: (error, _) => ErrorRetryView(
          error: error,
          onRetry: () => ref.read(tagsControllerProvider.notifier).refresh(),
        ),
        data: (tags) {
          final visible = showArchived
              ? tags
              : [
                  for (final t in tags)
                    if (!t.isArchived) t,
                ];
          final missingPresets = DefaultTagsCatalog.missingFrom(tags);

          if (visible.isEmpty) {
            return RefreshIndicator(
              onRefresh: () =>
                  ref.read(tagsControllerProvider.notifier).refresh(),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverFillRemaining(
                    child: EmptyStateView(
                      icon: Icons.label_outline_rounded,
                      title: 'No tags yet',
                      subtitle:
                          'Add frequently used tags like Study, Sleeping, '
                          'Eating & Power Nap in one tap, or create your own.',
                      action: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (missingPresets.isNotEmpty) ...[
                            FilledButton.icon(
                              onPressed: _addingPresets
                                  ? null
                                  : () => _addDefaultPresets(
                                      context,
                                      missingPresets,
                                    ),
                              icon: _addingPresets
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.auto_awesome_outlined),
                              label: Text(
                                _addingPresets
                                    ? 'Adding default tags…'
                                    : 'Add default tags',
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          OutlinedButton.icon(
                            onPressed: () =>
                                showTagFormSheet(context, allTags: tags),
                            icon: const Icon(Icons.add),
                            label: const Text('Create your first tag'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          final fullTree = TagTree(tags);
          final visibleTree = TagTree(visible);
          final flatNodes = _visibleNodes(visibleTree);
          final showPresetsCard = missingPresets.isNotEmpty;
          final presetsExpanded =
              _presetsExpandedOverride ??
              (visibleTree.buildForest().length < 5);

          return RefreshIndicator(
            onRefresh: () =>
                ref.read(tagsControllerProvider.notifier).refresh(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
              itemCount: flatNodes.length + (showPresetsCard ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                if (showPresetsCard && index == flatNodes.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _FrequentlyUsedTagsCard(
                      presets: missingPresets,
                      expanded: presetsExpanded,
                      busy: _addingPresets,
                      onToggleExpanded: () => setState(
                        () => _presetsExpandedOverride = !presetsExpanded,
                      ),
                      onAddOne: (preset) => _addDefaultPresets(context, [
                        preset,
                      ], singleName: preset.name),
                      onAddAll: () =>
                          _addDefaultPresets(context, missingPresets),
                    ),
                  );
                }

                final node = flatNodes[index];
                final hasChildren = node.children.isNotEmpty;
                final isExpanded = _expandedIds.contains(node.tag.id);

                return _TagTile(
                  node: node,
                  isExpanded: isExpanded,
                  effectiveColorHex: fullTree.effectiveColor(node.tag.id),
                  breadcrumb: node.depth >= 2
                      ? fullTree
                            .pathTo(node.tag.id)
                            .take(node.depth)
                            .map((t) => t.name)
                            .join(' › ')
                      : null,
                  onToggleExpand: hasChildren
                      ? () => _toggleExpanded(node.tag.id)
                      : null,
                  onEdit: () => showTagFormSheet(
                    context,
                    editing: node.tag,
                    allTags: tags,
                  ),
                  onAddSubTag: node.tag.isArchived
                      ? null
                      : () async {
                          await showTagFormSheet(
                            context,
                            initialParentId: node.tag.id,
                            allTags: tags,
                          );
                          if (mounted) {
                            setState(() => _expandedIds.add(node.tag.id));
                          }
                        },
                  onToggleArchive: () => _toggleArchive(context, node.tag),
                  onDelete: () => _confirmDelete(
                    context,
                    node.tag,
                    subTagCount: fullTree.descendantIdsOf(node.tag.id).length,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleArchive(BuildContext context, Tag tag) async {
    final targetArchived = !tag.isArchived;
    try {
      await ref
          .read(tagsControllerProvider.notifier)
          .setArchived(tag.id, archived: targetArchived);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              targetArchived
                  ? 'Archived "${tag.name}"'
                  : 'Restored "${tag.name}"',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    Tag tag, {
    required int subTagCount,
  }) async {
    final subTagWarning = subTagCount > 0
        ? ' This will also delete $subTagCount nested '
              '${subTagCount == 1 ? 'sub-tag' : 'sub-tags'}.'
        : '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${tag.name}"?'),
        content: Text(
          'This permanently removes the tag.$subTagWarning '
          'If cards already use it, archive it instead to keep your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await ref.read(tagsControllerProvider.notifier).deleteTag(tag.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Deleted "${tag.name}"')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    }
  }
}

enum _TagMenuAction { edit, addSubTag, archive, restore, delete }

class _TagTile extends StatelessWidget {
  const _TagTile({
    required this.node,
    required this.isExpanded,
    required this.effectiveColorHex,
    required this.breadcrumb,
    required this.onToggleExpand,
    required this.onEdit,
    required this.onAddSubTag,
    required this.onToggleArchive,
    required this.onDelete,
  });

  final TagNode node;
  final bool isExpanded;
  final String? effectiveColorHex;
  final String? breadcrumb;
  final VoidCallback? onToggleExpand;
  final VoidCallback onEdit;
  final VoidCallback? onAddSubTag;
  final VoidCallback onToggleArchive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tag = node.tag;
    final accent =
        parseHexColor(effectiveColorHex) ?? theme.colorScheme.primary;
    // Cap horizontal indent at 4 levels so deeply nested tags stay readable.
    final indent = (node.depth.clamp(0, 4)) * 20.0;

    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onToggleExpand ?? onEdit,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                if (node.depth > 0) ...[
                  Container(
                    width: 3,
                    height: 28,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
                CircleAvatar(
                  radius: 18,
                  backgroundColor: accent.withValues(
                    alpha: tag.isArchived ? 0.1 : 0.16,
                  ),
                  child: Icon(
                    TagVisuals.iconFor(tag.icon),
                    size: 18,
                    color: tag.isArchived
                        ? theme.colorScheme.onSurfaceVariant
                        : accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              tag.name,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontStyle: tag.isArchived
                                    ? FontStyle.italic
                                    : null,
                                color: tag.isArchived
                                    ? theme.colorScheme.onSurfaceVariant
                                    : null,
                              ),
                            ),
                          ),
                          if (tag.isArchived) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Archived',
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (breadcrumb != null || node.children.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          [
                            ?breadcrumb,
                            if (node.children.isNotEmpty)
                              '${node.children.length} '
                                  '${node.children.length == 1 ? 'sub-tag' : 'sub-tags'}',
                          ].join(' • '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                if (onToggleExpand != null)
                  IconButton(
                    tooltip: isExpanded
                        ? 'Collapse sub-tags'
                        : 'Expand sub-tags',
                    icon: Icon(
                      isExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                    ),
                    onPressed: onToggleExpand,
                  ),
                if (onAddSubTag != null)
                  IconButton(
                    tooltip: 'Add sub-tag',
                    icon: const Icon(Icons.add_circle_outline, size: 20),
                    onPressed: onAddSubTag,
                  ),
                PopupMenuButton<_TagMenuAction>(
                  tooltip: 'Tag actions',
                  onSelected: (action) {
                    switch (action) {
                      case _TagMenuAction.edit:
                        onEdit();
                      case _TagMenuAction.addSubTag:
                        onAddSubTag?.call();
                      case _TagMenuAction.archive:
                      case _TagMenuAction.restore:
                        onToggleArchive();
                      case _TagMenuAction.delete:
                        onDelete();
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: _TagMenuAction.edit,
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Edit'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    if (!tag.isArchived)
                      const PopupMenuItem(
                        value: _TagMenuAction.addSubTag,
                        child: ListTile(
                          leading: Icon(Icons.subdirectory_arrow_right),
                          title: Text('Add sub-tag'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    PopupMenuItem(
                      value: tag.isArchived
                          ? _TagMenuAction.restore
                          : _TagMenuAction.archive,
                      child: ListTile(
                        leading: Icon(
                          tag.isArchived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                        ),
                        title: Text(tag.isArchived ? 'Restore' : 'Archive'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: _TagMenuAction.delete,
                      child: ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: theme.colorScheme.error,
                        ),
                        title: Text(
                          'Delete',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FrequentlyUsedTagsCard extends StatelessWidget {
  const _FrequentlyUsedTagsCard({
    required this.presets,
    required this.expanded,
    required this.busy,
    required this.onToggleExpanded,
    required this.onAddOne,
    required this.onAddAll,
  });

  final List<DefaultTagPreset> presets;
  final bool expanded;
  final bool busy;
  final VoidCallback onToggleExpanded;
  final ValueChanged<DefaultTagPreset> onAddOne;
  final VoidCallback onAddAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onToggleExpanded,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Frequently used tags',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${presets.length} available • tap to add',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: expanded
                          ? 'Collapse frequently used tags'
                          : 'Expand frequently used tags',
                      icon: Icon(
                        expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                      ),
                      onPressed: onToggleExpanded,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in presets)
                      _PresetTagChip(
                        preset: preset,
                        disabled: busy,
                        onPressed: () => onAddOne(preset),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilledButton.tonalIcon(
                  onPressed: busy ? null : onAddAll,
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.playlist_add_rounded),
                  label: Text(
                    busy
                        ? 'Adding tags…'
                        : 'Add all ${presets.length} default tags',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PresetTagChip extends StatelessWidget {
  const _PresetTagChip({
    required this.preset,
    required this.disabled,
    required this.onPressed,
  });

  final DefaultTagPreset preset;
  final bool disabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = parseHexColor(preset.color) ?? theme.colorScheme.primary;

    return ActionChip(
      avatar: Icon(TagVisuals.iconFor(preset.icon), size: 16, color: accent),
      label: Text(preset.name),
      backgroundColor: accent.withValues(alpha: 0.08),
      side: BorderSide(color: accent.withValues(alpha: 0.3)),
      visualDensity: VisualDensity.compact,
      onPressed: disabled ? null : onPressed,
    );
  }
}
