import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/extensions/color_extensions.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
import 'package:life_tracker/features/daily_tracker/presentation/widgets/templates_sheets.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:life_tracker/shared/widgets/tag_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Manage reusable card templates (`muhasaba.card_templates`).
class TemplatesScreen extends ConsumerWidget {
  const TemplatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templatesAsync = ref.watch(cardTemplatesControllerProvider);
    final tagsAsync = ref.watch(tagCatalogProvider);
    final allTags = tagsAsync.value ?? const <Tag>[];
    final tagTree = TagTree(allTags);

    return Scaffold(
      appBar: AppBar(title: const Text('Card templates')),
      floatingActionButton: templatesAsync.hasValue
          ? FloatingActionButton.extended(
              heroTag: 'templates_fab',
              onPressed: () => showTemplateFormSheet(context, allTags: allTags),
              icon: const Icon(Icons.add),
              label: const Text('New template'),
            )
          : null,
      body: templatesAsync.when(
        loading: () => const LoadingView(label: 'Loading templates…'),
        error: (error, _) => ErrorRetryView(
          error: error,
          onRetry: () =>
              ref.read(cardTemplatesControllerProvider.notifier).refresh(),
        ),
        data: (templates) {
          if (templates.isEmpty) {
            return EmptyStateView(
              icon: Icons.bookmarks_outlined,
              title: 'No templates yet',
              subtitle:
                  'Create reusable templates for everyday cards like Breakfast '
                  'or Study sessions.',
              action: FilledButton.icon(
                onPressed: () =>
                    showTemplateFormSheet(context, allTags: allTags),
                icon: const Icon(Icons.add),
                label: const Text('Create template'),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () =>
                ref.read(cardTemplatesControllerProvider.notifier).refresh(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
              itemCount: templates.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final t = templates[index];
                final tag = tagTree[t.tagId];
                final accent =
                    parseHexColor(tagTree.effectiveColor(t.tagId)) ??
                    Theme.of(context).colorScheme.primary;
                final timeLabel = _timeSummary(t);
                final pathLabel = tagTree.pathLabel(t.tagId);

                return Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    onTap: () => showTemplateFormSheet(
                      context,
                      allTags: allTags,
                      editing: t,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: accent.withValues(alpha: 0.15),
                      child: Icon(
                        TagVisuals.iconFor(tag?.icon),
                        color: accent,
                        size: 18,
                      ),
                    ),
                    title: Text(t.title),
                    subtitle: Text(
                      [
                        ?timeLabel,
                        if (pathLabel.isNotEmpty) pathLabel,
                      ].join(' • '),
                    ),
                    trailing: IconButton(
                      tooltip: 'Delete template',
                      icon: Icon(
                        Icons.delete_outline,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      onPressed: () => _confirmDelete(context, ref, t),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  String? _timeSummary(CardTemplate t) {
    if (t.defaultStart != null && t.defaultEnd != null) {
      return '${t.defaultStart!.to12HourString()} – ${t.defaultEnd!.to12HourString()}';
    }
    if (t.defaultStart != null) return t.defaultStart!.to12HourString();
    if (t.defaultEnd != null) return 'Until ${t.defaultEnd!.to12HourString()}';
    return null;
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    CardTemplate template,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${template.title}"?'),
        content: const Text(
          'Existing cards created from this template will remain untouched.',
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
      await ref
          .read(cardTemplatesControllerProvider.notifier)
          .deleteTemplate(template.id);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    }
  }
}
