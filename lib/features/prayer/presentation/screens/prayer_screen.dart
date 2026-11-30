import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/prayer/domain/prayer_stats.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/features/prayer/presentation/providers/prayer_providers.dart';
import 'package:life_tracker/features/prayer/presentation/screens/prayer_settings_screen.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:life_tracker/shared/widgets/settings_action_button.dart';
import 'package:material_ui/material_ui.dart';

class PrayerScreen extends ConsumerWidget {
  const PrayerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(prayerStatsProvider);
    final settings = ref.watch(prayerSettingsControllerProvider).value;
    final todaySchedule = ref.watch(todayPrayerScheduleProvider);
    final generatorState = ref.watch(prayerGeneratorControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Prayer'),
        actions: [
          IconButton(
            tooltip: 'Prayer times settings',
            icon: const Icon(Icons.schedule_outlined),
            onPressed: () => unawaited(context.push(prayerSettingsRoutePath)),
          ),
          const SettingsActionButton(),
        ],
      ),
      body: statsAsync.when(
        loading: () => const LoadingView(label: 'Computing prayer stats…'),
        error: (error, _) => ErrorRetryView(
          error: error,
          onRetry: () {
            ref.invalidate(tagCatalogProvider);
            ref.invalidate(prayerStatsProvider);
          },
        ),
        data: (stats) {
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(tagCatalogProvider);
              ref.invalidate(prayerStatsProvider);
              await ref.read(prayerStatsProvider.future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 32),
              children: [
                _TodayPrayerCard(
                  stats: stats,
                  schedule: todaySchedule,
                  isAutoMode: settings?.mode == 'auto',
                  generating: generatorState.isLoading,
                  onGenerate: () => _generateToday(context, ref),
                  onOpenSettings: () =>
                      unawaited(context.push(prayerSettingsRoutePath)),
                ),
                const SizedBox(height: 12),
                _PrayerSummaryGrid(stats: stats),
                const SizedBox(height: 12),
                _PrayerHeatmapCard(stats: stats),
                const SizedBox(height: 12),
                _PerPrayerRateCard(stats: stats),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _generateToday(BuildContext context, WidgetRef ref) async {
    try {
      final created = await ref
          .read(prayerGeneratorControllerProvider.notifier)
          .generateTodayCards();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              created == 0
                  ? 'All 5 prayer cards already exist for today.'
                  : 'Added $created prayer ${created == 1 ? 'card' : 'cards'} to Today.',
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
}

class _TodayPrayerCard extends StatelessWidget {
  const _TodayPrayerCard({
    required this.stats,
    required this.schedule,
    required this.isAutoMode,
    required this.generating,
    required this.onGenerate,
    required this.onOpenSettings,
  });

  final PrayerStats stats;
  final DailyPrayerTimes? schedule;
  final bool isAutoMode;
  final bool generating;
  final VoidCallback onGenerate;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allDone = stats.completedAllFiveToday;
    final doneCount = stats.todayCompletedCount;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor:
                      (allDone
                              ? const Color(0xFF10B981)
                              : theme.colorScheme.primary)
                          .withValues(alpha: 0.15),
                  child: Icon(
                    allDone ? Icons.verified_rounded : Icons.mosque_outlined,
                    color: allDone
                        ? const Color(0xFF10B981)
                        : theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        allDone
                            ? 'All 5 prayers completed today!'
                            : '$doneCount of 5 prayers completed today',
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        DateFormat('EEEE, MMM d').format(stats.today),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                ActionChip(
                  avatar: Icon(
                    isAutoMode ? Icons.my_location_rounded : Icons.tune_rounded,
                    size: 15,
                  ),
                  label: Text(isAutoMode ? 'Auto' : 'Manual'),
                  visualDensity: VisualDensity.compact,
                  onPressed: onOpenSettings,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final prayer in PrayerName.values)
                  _PrayerPill(
                    prayer: prayer,
                    status: stats.todayStatusByPrayer[prayer],
                    time: schedule?.times[prayer],
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: generating ? null : onGenerate,
              icon: generating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_outlined),
              label: Text(
                generating
                    ? 'Generating prayer cards…'
                    : "Generate today's prayer cards",
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrayerPill extends StatelessWidget {
  const _PrayerPill({required this.prayer, required this.status, this.time});

  final PrayerName prayer;
  final CardStatus? status;
  final ClockTime? time;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, color) = switch (status) {
      CardStatus.done => (Icons.check_circle_rounded, const Color(0xFF10B981)),
      CardStatus.skipped => (Icons.cancel_outlined, theme.colorScheme.error),
      CardStatus.pending => (
        Icons.radio_button_unchecked_rounded,
        theme.colorScheme.primary,
      ),
      null => (Icons.remove_circle_outline, theme.colorScheme.outline),
    };

    return Column(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(height: 4),
        Text(
          prayer.displayName,
          style: theme.textTheme.labelSmall?.copyWith(
            color: status == null ? theme.colorScheme.onSurfaceVariant : null,
          ),
        ),
        if (time != null) ...[
          const SizedBox(height: 2),
          Text(
            time!.toDisplayString(),
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _PrayerSummaryGrid extends StatelessWidget {
  const _PrayerSummaryGrid({required this.stats});

  final PrayerStats stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _MetricCard(
            icon: Icons.local_fire_department_outlined,
            value: '${stats.currentStreak}d',
            label: 'Current streak',
            accent: const Color(0xFFF97316),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricCard(
            icon: Icons.emoji_events_outlined,
            value: '${stats.longestStreak}d',
            label: 'Longest streak',
            accent: const Color(0xFF10B981),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetricCard(
            icon: Icons.event_busy_outlined,
            value: '${stats.missedCount}',
            label: 'Missed',
            accent: Theme.of(context).colorScheme.error,
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.accent,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            Icon(icon, color: accent, size: 22),
            const SizedBox(height: 6),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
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

class _PrayerHeatmapCard extends StatelessWidget {
  const _PrayerHeatmapCard({required this.stats});

  final PrayerStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = stats.dailyStatus.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    // Arrange into 7-row columns (weeks) like a contribution heatmap.
    final weeks = <List<MapEntry<DateTime, PrayerDayStatus>>>[];
    for (var i = 0; i < entries.length; i += 7) {
      weeks.add(entries.sublist(i, (i + 7).clamp(0, entries.length)));
    }

    Color colorFor(PrayerDayStatus status) => switch (status) {
      PrayerDayStatus.full => const Color(0xFF10B981),
      PrayerDayStatus.partial => const Color(0xFFF59E0B),
      PrayerDayStatus.missed => theme.colorScheme.error.withValues(alpha: 0.45),
      PrayerDayStatus.untracked => theme.colorScheme.surfaceContainerHighest,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('12-week calendar heatmap', style: theme.textTheme.titleSmall),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final week in weeks)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Column(
                        children: [
                          for (final cell in week)
                            Tooltip(
                              message:
                                  '${DateFormat('MMM d').format(cell.key)}: ${cell.value.name}',
                              child: Container(
                                width: 18,
                                height: 18,
                                margin: const EdgeInsets.only(bottom: 4),
                                decoration: BoxDecoration(
                                  color: colorFor(cell.value),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                _LegendDot(
                  color: colorFor(PrayerDayStatus.full),
                  label: 'Full (5/5)',
                ),
                _LegendDot(
                  color: colorFor(PrayerDayStatus.partial),
                  label: 'Partial',
                ),
                _LegendDot(
                  color: colorFor(PrayerDayStatus.missed),
                  label: 'Missed',
                ),
                _LegendDot(
                  color: colorFor(PrayerDayStatus.untracked),
                  label: 'No data',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _PerPrayerRateCard extends StatelessWidget {
  const _PerPrayerRateCard({required this.stats});

  final PrayerStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Per-prayer completion rate',
                  style: theme.textTheme.titleSmall,
                ),
                const Spacer(),
                if (stats.trackedDaysCount > 0)
                  Text(
                    '${stats.trackedDaysCount}d tracked',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (stats.trackedDaysCount == 0)
              Text(
                'Generate prayer cards and tick them off in Today to start '
                'building your stats.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (final prayer in PrayerName.values) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            prayer.displayName,
                            style: theme.textTheme.bodyMedium,
                          ),
                          const Spacer(),
                          Text(
                            '${((stats.perPrayerCompletionRate[prayer] ?? 0) * 100).round()}%',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: stats.perPrayerCompletionRate[prayer] ?? 0,
                          minHeight: 7,
                          color: const Color(0xFF10B981),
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
