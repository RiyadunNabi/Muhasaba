import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/presentation/providers/habit_providers.dart';
import 'package:life_tracker/features/habits/presentation/widgets/habit_form_sheet.dart';
import 'package:life_tracker/features/habits/presentation/widgets/live_streak_timer.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:life_tracker/shared/widgets/settings_action_button.dart';
import 'package:material_ui/material_ui.dart';

class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habitsAsync = ref.watch(habitsControllerProvider);
    final showArchived = ref.watch(showArchivedHabitsProvider);
    final allHabits = habitsAsync.value ?? const <Habit>[];
    final archivedCount = allHabits.where((h) => h.isArchived).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Habits'),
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
                  ref.read(showArchivedHabitsProvider.notifier).toggle(),
            ),
          const SettingsActionButton(),
        ],
      ),
      floatingActionButton: habitsAsync.hasValue
          ? FloatingActionButton.extended(
              heroTag: 'habits_fab',
              onPressed: () => showHabitFormSheet(context),
              icon: const Icon(Icons.add),
              label: const Text('New habit'),
            )
          : null,
      body: habitsAsync.when(
        loading: () => const LoadingView(label: 'Loading habits…'),
        error: (error, _) => ErrorRetryView(
          error: error,
          onRetry: () => ref.read(habitsControllerProvider.notifier).refresh(),
        ),
        data: (habits) {
          final visible = showArchived
              ? habits
              : [
                  for (final h in habits)
                    if (!h.isArchived) h,
                ];

          if (visible.isEmpty) {
            return RefreshIndicator(
              onRefresh: () =>
                  ref.read(habitsControllerProvider.notifier).refresh(),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverFillRemaining(
                    child: EmptyStateView(
                      icon: Icons.timer_outlined,
                      title: 'No habits tracked yet',
                      subtitle:
                          'Add a bad habit you want to quit (like Scrolling '
                          'Facebook) to start your live abstinence timer.',
                      action: FilledButton.icon(
                        onPressed: () => showHabitFormSheet(context),
                        icon: const Icon(Icons.add),
                        label: const Text('Add a habit'),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () =>
                ref.read(habitsControllerProvider.notifier).refresh(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 92),
              itemCount: visible.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final habit = visible[index];
                return _HabitCard(
                  habit: habit,
                  onTap: () => unawaited(context.push('/habits/${habit.id}')),
                  onRelapse: () =>
                      unawaited(showRelapseDialog(context, ref, habit)),
                  onEdit: () => showHabitFormSheet(context, editing: habit),
                  onToggleArchive: () => _toggleArchive(context, ref, habit),
                  onDelete: () => _confirmDelete(context, ref, habit),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleArchive(
    BuildContext context,
    WidgetRef ref,
    Habit habit,
  ) async {
    try {
      await ref
          .read(habitsControllerProvider.notifier)
          .updateHabit(habit.copyWith(isArchived: !habit.isArchived));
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
    WidgetRef ref,
    Habit habit,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${habit.name}"?'),
        content: const Text(
          'This permanently deletes the habit and its entire streak history. '
          'Archive it instead if you want to keep your past streaks.',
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
      await ref.read(habitsControllerProvider.notifier).deleteHabit(habit.id);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    }
  }
}

enum _HabitAction { details, edit, archive, delete }

class _HabitCard extends StatelessWidget {
  const _HabitCard({
    required this.habit,
    required this.onTap,
    required this.onRelapse,
    required this.onEdit,
    required this.onToggleArchive,
    required this.onDelete,
  });

  final Habit habit;
  final VoidCallback onTap;
  final VoidCallback onRelapse;
  final VoidCallback onEdit;
  final VoidCallback onToggleArchive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final startedLabel = DateFormat('MMM d, y • h:mm a')
        .format(habit.currentStartAt);

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                habit.name,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (habit.isArchived) ...[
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
                        const SizedBox(height: 2),
                        Text(
                          'Since $startedLabel',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<_HabitAction>(
                    tooltip: 'Habit actions',
                    onSelected: (action) {
                      switch (action) {
                        case _HabitAction.details:
                          onTap();
                        case _HabitAction.edit:
                          onEdit();
                        case _HabitAction.archive:
                          onToggleArchive();
                        case _HabitAction.delete:
                          onDelete();
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: _HabitAction.details,
                        child: ListTile(
                          leading: Icon(Icons.insights_outlined),
                          title: Text('Stats & history'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const PopupMenuItem(
                        value: _HabitAction.edit,
                        child: ListTile(
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Edit'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem(
                        value: _HabitAction.archive,
                        child: ListTile(
                          leading: Icon(
                            habit.isArchived
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined,
                          ),
                          title: Text(habit.isArchived ? 'Restore' : 'Archive'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: _HabitAction.delete,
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: LiveStreakTimer(
                      startAt: habit.currentStartAt,
                      compact: true,
                    ),
                  ),
                  if (!habit.isArchived)
                    OutlinedButton.icon(
                      onPressed: onRelapse,
                      icon: Icon(
                        Icons.restart_alt_rounded,
                        size: 18,
                        color: theme.colorScheme.error,
                      ),
                      label: Text(
                        'Relapse',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: theme.colorScheme.error),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
