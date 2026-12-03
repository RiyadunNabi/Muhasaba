import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/presentation/providers/habit_providers.dart';
import 'package:life_tracker/features/habits/presentation/widgets/habit_form_sheet.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:life_tracker/shared/widgets/settings_action_button.dart';
import 'package:material_ui/material_ui.dart';

const _habitAccent = Color(0xFFF44E66);

class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habitsAsync = ref.watch(habitsControllerProvider);
    final showArchived = ref.watch(showArchivedHabitsProvider);
    final allHabits = habitsAsync.value ?? const <Habit>[];
    final archivedCount = allHabits.where((h) => h.isArchived).length;
    final theme = Theme.of(context);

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
          ? FloatingActionButton(
              heroTag: 'habits_fab',
              tooltip: 'New habit',
              backgroundColor: _habitAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              onPressed: () => showHabitFormSheet(context),
              child: const Icon(Icons.add_rounded, size: 28),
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
                      icon: Icons.all_inclusive_rounded,
                      title: 'No habits tracked yet',
                      subtitle:
                          'Add a bad habit you commit to quit to start your '
                          'live abstinence timer and milestone tracker.',
                      action: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _habitAccent,
                          foregroundColor: Colors.white,
                        ),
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: visible.length + 1,
              separatorBuilder: (_, index) =>
                  SizedBox(height: index == 0 ? 14 : 12),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(left: 2, top: 4),
                    child: Text(
                      'I commit to quit:',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  );
                }
                final habit = visible[index - 1];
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

enum _HabitAction { relapse, details, edit, archive, delete }

class _HabitCard extends StatefulWidget {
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
  State<_HabitCard> createState() => _HabitCardState();
}

class _HabitCardState extends State<_HabitCard> {
  Timer? _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatAbstinence(Duration elapsed) {
    final safe = elapsed.isNegative ? Duration.zero : elapsed;
    final days = safe.inDays;
    final hours = safe.inHours.remainder(24);
    final minutes = safe.inMinutes.remainder(60);
    final seconds = safe.inSeconds.remainder(60);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${days}d ${two(hours)}h ${two(minutes)}m ${two(seconds)}s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final habit = widget.habit;
    final elapsed = _now.difference(habit.currentStartAt);
    final safeElapsed = elapsed.isNegative ? Duration.zero : elapsed;
    final milestone = HabitMilestone.forDuration(safeElapsed);

    final cardColor = isDark ? const Color(0xFF1A1D24) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF2D3340)
        : theme.colorScheme.outlineVariant;

    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: widget.onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
          ),
          padding: const EdgeInsets.fromLTRB(18, 16, 8, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SizedBox(
                    width: 44,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(
                        Icons.all_inclusive_rounded,
                        color: _habitAccent,
                        size: 30,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            habit.name,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (habit.isArchived) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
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
                  ),
                  PopupMenuButton<_HabitAction>(
                    tooltip: 'Habit actions',
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onSelected: (action) {
                      switch (action) {
                        case _HabitAction.relapse:
                          widget.onRelapse();
                        case _HabitAction.details:
                          widget.onTap();
                        case _HabitAction.edit:
                          widget.onEdit();
                        case _HabitAction.archive:
                          widget.onToggleArchive();
                        case _HabitAction.delete:
                          widget.onDelete();
                      }
                    },
                    itemBuilder: (context) => [
                      if (!habit.isArchived)
                        const PopupMenuItem(
                          value: _HabitAction.relapse,
                          child: ListTile(
                            leading: Icon(
                              Icons.restart_alt_rounded,
                              color: _habitAccent,
                            ),
                            title: Text(
                              'Log relapse',
                              style: TextStyle(color: _habitAccent),
                            ),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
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
              Padding(
                padding: const EdgeInsets.only(left: 44, right: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    Text(
                      'Abstinence Time',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatAbstinence(safeElapsed),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Text(
                          milestone.label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${milestone.percent}%',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _HabitMilestoneBar(progress: milestone.progress),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Segmented pill progress bar matching the coral filled bar + crisp gap +
/// dark remainder pill with trailing coral stop indicator dot.
class _HabitMilestoneBar extends StatelessWidget {
  const _HabitMilestoneBar({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final trackColor = isDark
        ? const Color(0xFF343842)
        : theme.colorScheme.surfaceContainerHighest;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        const barHeight = 10.0;
        const gap = 5.0;
        final clamped = progress.clamp(0.0, 1.0);

        if (clamped <= 0.0) {
          return Container(
            height: barHeight,
            width: totalWidth,
            decoration: BoxDecoration(
              color: trackColor,
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 3),
            child: _stopDot(),
          );
        }

        if (clamped >= 0.99) {
          return Container(
            height: barHeight,
            width: totalWidth,
            decoration: BoxDecoration(
              color: _habitAccent,
              borderRadius: BorderRadius.circular(999),
            ),
          );
        }

        final usable = (totalWidth - gap).clamp(0.0, totalWidth);
        final filledWidth = (usable * clamped).clamp(
          barHeight,
          (usable - barHeight).clamp(barHeight, usable),
        );
        final remainingWidth = (usable - filledWidth).clamp(0.0, usable);

        return Row(
          children: [
            Container(
              height: barHeight,
              width: filledWidth,
              decoration: BoxDecoration(
                color: _habitAccent,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: gap),
            Container(
              height: barHeight,
              width: remainingWidth,
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 3),
              child: remainingWidth >= 14 ? _stopDot() : null,
            ),
          ],
        );
      },
    );
  }

  Widget _stopDot() {
    return Container(
      width: 4.5,
      height: 4.5,
      decoration: const BoxDecoration(
        color: _habitAccent,
        shape: BoxShape.circle,
      ),
    );
  }
}
