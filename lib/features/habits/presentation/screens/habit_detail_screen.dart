import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/domain/habit_use_cases.dart';
import 'package:life_tracker/features/habits/presentation/providers/habit_providers.dart';
import 'package:life_tracker/features/habits/presentation/widgets/habit_form_sheet.dart';
import 'package:life_tracker/features/habits/presentation/widgets/live_streak_timer.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:material_ui/material_ui.dart';

class HabitDetailScreen extends ConsumerWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final String habitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habitsAsync = ref.watch(habitsControllerProvider);
    final streaksAsync = ref.watch(habitStreaksProvider(habitId));

    Habit? habit;
    for (final h in habitsAsync.value ?? const <Habit>[]) {
      if (h.id == habitId) {
        habit = h;
        break;
      }
    }

    if (habitsAsync.isLoading && habit == null) {
      return const Scaffold(body: LoadingView(label: 'Loading habit…'));
    }

    if (habit == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Habit')),
        body: const EmptyStateView(
          icon: Icons.help_outline,
          title: 'Habit not found',
        ),
      );
    }

    final activeHabit = habit;

    return Scaffold(
      appBar: AppBar(
        title: Text(activeHabit.name),
        actions: [
          IconButton(
            tooltip: 'Edit habit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showHabitFormSheet(context, editing: activeHabit),
          ),
        ],
      ),
      body: streaksAsync.when(
        loading: () => const LoadingView(label: 'Loading streak history…'),
        error: (error, _) => ErrorRetryView(
          error: error,
          onRetry: () => ref.invalidate(habitStreaksProvider(habitId)),
        ),
        data: (streaks) {
          final stats = computeHabitStats(
            habit: activeHabit,
            streaks: streaks,
            now: DateTime.now(),
          );

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(habitStreaksProvider(habitId));
              await ref.read(habitStreaksProvider(habitId).future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Current streak',
                          style: Theme.of(context).textTheme.titleSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        LiveStreakTimer(startAt: activeHabit.currentStartAt),
                        const SizedBox(height: 16),
                        if (!activeHabit.isArchived)
                          OutlinedButton.icon(
                            onPressed: () =>
                                showRelapseDialog(context, ref, activeHabit),
                            icon: Icon(
                              Icons.restart_alt_rounded,
                              color: Theme.of(context).colorScheme.error,
                            ),
                            label: Text(
                              'Log relapse & reset',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _HabitStatsGrid(stats: stats),
                const SizedBox(height: 12),
                _StreakHistoryChart(
                  streaks: streaks,
                  currentStreak: stats.currentStreak,
                ),
                const SizedBox(height: 12),
                _StreakHistoryList(streaks: streaks),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HabitStatsGrid extends StatelessWidget {
  const _HabitStatsGrid({required this.stats});

  final HabitStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            label: 'Best streak',
            value: formatCompactDuration(stats.bestStreak),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _StatTile(
            label: 'Average',
            value: formatCompactDuration(stats.averageStreak),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _StatTile(label: 'Relapses', value: '${stats.relapseCount}'),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _StreakHistoryChart extends StatelessWidget {
  const _StreakHistoryChart({
    required this.streaks,
    required this.currentStreak,
  });

  final List<HabitStreak> streaks;
  final Duration currentStreak;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Show up to the 9 most recent finished streaks chronologically + current.
    final recentPast = streaks.take(9).toList().reversed.toList();
    final durations = <Duration>[
      for (final s in recentPast) s.duration,
      currentStreak,
    ];

    final maxMinutes = durations
        .map((d) => d.inMinutes)
        .fold<int>(0, (a, b) => a > b ? a : b);
    final useDays = maxMinutes >= 24 * 60;
    final unitLabel = useDays ? 'days' : 'hours';

    double toUnit(Duration d) =>
        useDays ? d.inMinutes / (24 * 60.0) : d.inSeconds / 3600.0;

    final maxY = durations
        .map(toUnit)
        .fold<double>(1.0, (a, b) => a > b ? a : b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Streak history ($unitLabel)',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 180,
              child: BarChart(
                BarChartData(
                  maxY: maxY * 1.2,
                  gridData: const FlGridData(drawVerticalLine: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 34,
                        getTitlesWidget: (value, meta) => Text(
                          value.toStringAsFixed(value < 10 ? 1 : 0),
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= durations.length) {
                            return const SizedBox.shrink();
                          }
                          final isCurrent = idx == durations.length - 1;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              isCurrent ? 'Now' : '#${idx + 1}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: isCurrent ? FontWeight.bold : null,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < durations.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: toUnit(durations[i]),
                            width: 18,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                            color: i == durations.length - 1
                                ? theme.colorScheme.primary
                                : theme.colorScheme.secondary.withValues(
                                    alpha: 0.65,
                                  ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StreakHistoryList extends StatelessWidget {
  const _StreakHistoryList({required this.streaks});

  final List<HabitStreak> streaks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fmt = DateFormat('MMM d, y');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Past streaks', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            if (streaks.isEmpty)
              Text(
                'No relapses recorded yet — keep going!',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (var i = 0; i < streaks.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    formatCompactDuration(streaks[i].duration),
                    style: theme.textTheme.titleSmall,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${fmt.format(streaks[i].startedAt)} → ${fmt.format(streaks[i].endedAt)}',
                      ),
                      if (streaks[i].note != null &&
                          streaks[i].note!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            streaks[i].note!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}
