import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
import 'package:life_tracker/features/daily_tracker/presentation/widgets/card_form_sheet.dart';
import 'package:life_tracker/features/daily_tracker/presentation/widgets/templates_sheets.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:life_tracker/shared/widgets/settings_action_button.dart';
import 'package:material_ui/material_ui.dart';

enum _ToolbarAction { addFromTemplates, copyYesterday, manageTemplates }

class DailyTrackerScreen extends ConsumerWidget {
  const DailyTrackerScreen({super.key});

  String _relativeTitle(DateTime date) {
    final today = dateOnly(DateTime.now());
    final diff = dateOnly(date).difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == -1) return 'Yesterday';
    if (diff == 1) return 'Tomorrow';
    return DateFormat('EEE, MMM d').format(date);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDate = ref.watch(selectedDateProvider);
    final cardsAsync = ref.watch(dailyCardsControllerProvider);
    final tagsAsync = ref.watch(tagCatalogProvider);
    final dayViews = ref.watch(dayViewsProvider);
    final activeView = ref.watch(activeDayViewProvider);

    final allTags = tagsAsync.value ?? const <Tag>[];
    final tagTree = TagTree(allTags);
    final isToday = selectedDate == dateOnly(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: Text(_relativeTitle(selectedDate)),
        actions: [
          if (dayViews.length > 1)
            PopupMenuButton<String>(
              tooltip: 'Switch day view',
              icon: Icon(activeView.icon),
              onSelected: (id) {
                unawaited(
                  ref
                      .read(preferredDayViewProvider.notifier)
                      .setPreferredView(id),
                );
              },
              itemBuilder: (context) => [
                for (final view in dayViews)
                  PopupMenuItem(
                    value: view.id,
                    child: ListTile(
                      leading: Icon(view.icon),
                      title: Text(view.displayName),
                      trailing: view.id == activeView.id
                          ? const Icon(Icons.check, size: 18)
                          : null,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
              ],
            ),
          PopupMenuButton<_ToolbarAction>(
            tooltip: 'Day tools',
            icon: const Icon(Icons.auto_awesome_motion_outlined),
            onSelected: (action) {
              switch (action) {
                case _ToolbarAction.addFromTemplates:
                  unawaited(_openAddFromTemplates(context, ref, allTags));
                case _ToolbarAction.copyYesterday:
                  unawaited(
                    _copyYesterday(
                      context,
                      ref,
                      hasExistingCards:
                          (cardsAsync.value ?? const []).isNotEmpty,
                    ),
                  );
                case _ToolbarAction.manageTemplates:
                  unawaited(context.push(templatesRoutePath));
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _ToolbarAction.addFromTemplates,
                child: ListTile(
                  leading: Icon(Icons.playlist_add_rounded),
                  title: Text('Add from templates'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _ToolbarAction.copyYesterday,
                child: ListTile(
                  leading: Icon(Icons.history_rounded),
                  title: Text("Copy yesterday's plan"),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: _ToolbarAction.manageTemplates,
                child: ListTile(
                  leading: Icon(Icons.bookmarks_outlined),
                  title: Text('Manage templates'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          const SettingsActionButton(),
        ],
      ),
      floatingActionButton: cardsAsync.hasValue
          ? FloatingActionButton.extended(
              heroTag: 'daily_tracker_fab',
              onPressed: () => showCardFormSheet(
                context,
                date: selectedDate,
                allTags: allTags,
              ),
              icon: const Icon(Icons.add),
              label: const Text('New card'),
            )
          : null,
      body: Column(
        children: [
          _DateNavigatorBar(
            date: selectedDate,
            isToday: isToday,
            onPrevious: () =>
                ref.read(selectedDateProvider.notifier).previousDay(),
            onNext: () => ref.read(selectedDateProvider.notifier).nextDay(),
            onPickDate: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: selectedDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (picked != null) {
                ref.read(selectedDateProvider.notifier).setDate(picked);
              }
            },
            onJumpToday: () =>
                ref.read(selectedDateProvider.notifier).goToToday(),
          ),
          Expanded(
            child: cardsAsync.when(
              loading: () => const LoadingView(label: 'Loading your day…'),
              error: (error, _) => ErrorRetryView(
                error: error,
                onRetry: () {
                  unawaited(
                    ref.read(dailyCardsControllerProvider.notifier).refresh(),
                  );
                  ref.invalidate(tagCatalogProvider);
                },
              ),
              data: (cards) {
                if (cards.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(tagCatalogProvider);
                      await ref
                          .read(dailyCardsControllerProvider.notifier)
                          .refresh();
                    },
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverFillRemaining(
                          child: EmptyStateView(
                            icon: Icons.event_note_outlined,
                            title: 'No cards planned',
                            subtitle:
                                'Plan this day by adding cards, pulling from '
                                'your templates or copying yesterday.',
                            action: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                FilledButton.icon(
                                  onPressed: () => showCardFormSheet(
                                    context,
                                    date: selectedDate,
                                    allTags: allTags,
                                  ),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add card'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _openAddFromTemplates(
                                    context,
                                    ref,
                                    allTags,
                                  ),
                                  icon: const Icon(Icons.playlist_add_rounded),
                                  label: const Text('Add from templates'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _copyYesterday(
                                    context,
                                    ref,
                                    hasExistingCards: false,
                                  ),
                                  icon: const Icon(Icons.history_rounded),
                                  label: const Text('Copy yesterday'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Column(
                  children: [
                    _DayProgressBar(cards: cards),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () async {
                          ref.invalidate(tagCatalogProvider);
                          await ref
                              .read(dailyCardsControllerProvider.notifier)
                              .refresh();
                        },
                        child: activeView.buildView(
                          context,
                          date: selectedDate,
                          cards: cards,
                          tagTree: tagTree,
                          onSetStatus: (card, status) =>
                              _setStatus(context, ref, card, status),
                          onEditCard: (card) => showCardFormSheet(
                            context,
                            date: selectedDate,
                            allTags: allTags,
                            editing: card,
                          ),
                          onDuplicateCard: (card) =>
                              _duplicateCard(context, ref, card),
                          onSaveAsTemplate: (card) =>
                              _saveAsTemplate(context, ref, card),
                          onDeleteCard: (card) =>
                              _confirmDeleteCard(context, ref, card),
                          onTapGap: (start, end) => showCardFormSheet(
                            context,
                            date: selectedDate,
                            allTags: allTags,
                            initialStartTime: start,
                            initialEndTime: end,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _setStatus(
    BuildContext context,
    WidgetRef ref,
    DayCard card,
    CardStatus status,
  ) async {
    try {
      await ref
          .read(dailyCardsControllerProvider.notifier)
          .setStatus(card.id, status);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    }
  }

  Future<void> _duplicateCard(
    BuildContext context,
    WidgetRef ref,
    DayCard card,
  ) async {
    try {
      await ref.read(dailyCardsControllerProvider.notifier).duplicateCard(card);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Duplicated "${card.title}"')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    }
  }

  Future<void> _saveAsTemplate(
    BuildContext context,
    WidgetRef ref,
    DayCard card,
  ) async {
    try {
      await ref
          .read(cardTemplatesControllerProvider.notifier)
          .createTemplate(
            CardTemplateDraft(
              tagId: card.tagId,
              title: card.title,
              defaultStart: card.startTime,
              defaultEnd: card.endTime,
            ),
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved "${card.title}" as a template')),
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

  Future<void> _openAddFromTemplates(
    BuildContext context,
    WidgetRef ref,
    List<Tag> allTags,
  ) async {
    final added = await showAddFromTemplatesSheet(context, allTags: allTags);
    if (added != null && added > 0 && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added $added ${added == 1 ? 'card' : 'cards'} from templates',
          ),
        ),
      );
    }
  }

  Future<void> _copyYesterday(
    BuildContext context,
    WidgetRef ref, {
    required bool hasExistingCards,
  }) async {
    if (hasExistingCards) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text("Copy yesterday's plan?"),
          content: const Text(
            'This day already has cards. Copying yesterday will append fresh '
            'pending copies to the existing list.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Copy anyway'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }

    try {
      final count = await ref
          .read(dailyCardsControllerProvider.notifier)
          .copyPreviousDayPlan();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              count == 0
                  ? 'No cards found on the previous day.'
                  : 'Copied $count ${count == 1 ? 'card' : 'cards'} from the previous day',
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

  Future<void> _confirmDeleteCard(
    BuildContext context,
    WidgetRef ref,
    DayCard card,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${card.title}"?'),
        content: const Text('This permanently deletes the card.'),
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
      await ref.read(dailyCardsControllerProvider.notifier).deleteCard(card.id);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    }
  }
}

class _DateNavigatorBar extends StatelessWidget {
  const _DateNavigatorBar({
    required this.date,
    required this.isToday,
    required this.onPrevious,
    required this.onNext,
    required this.onPickDate,
    required this.onJumpToday,
  });

  final DateTime date;
  final bool isToday;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onPickDate;
  final VoidCallback onJumpToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final formatted = DateFormat('EEEE, MMM d, y').format(date);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous day',
            icon: const Icon(Icons.chevron_left),
            onPressed: onPrevious,
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onPickDate,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        formatted,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!isToday)
            TextButton(onPressed: onJumpToday, child: const Text('Today')),
          IconButton(
            tooltip: 'Next day',
            icon: const Icon(Icons.chevron_right),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _DayProgressBar extends StatelessWidget {
  const _DayProgressBar({required this.cards});

  final List<DayCard> cards;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = cards.length;
    final done = cards.where((c) => c.status == CardStatus.done).length;
    final skipped = cards.where((c) => c.status == CardStatus.skipped).length;
    final progress = total == 0 ? 0.0 : done / total;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                '$done / $total done',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (skipped > 0) ...[
                const SizedBox(width: 8),
                Text(
                  '• $skipped skipped',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const Spacer(),
              Text(
                '${(progress * 100).round()}%',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: progress, minHeight: 6),
          ),
        ],
      ),
    );
  }
}
