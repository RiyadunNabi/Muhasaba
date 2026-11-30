import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/prayer/domain/prayer_stats.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/features/prayer/presentation/providers/prayer_providers.dart';
import 'package:life_tracker/features/prayer/presentation/screens/prayer_settings_screen.dart';
import 'package:life_tracker/features/prayer/presentation/widgets/schedule_prayers_sheet.dart';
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
                  onScheduleAll: () => _openScheduleSheet(context, ref, stats),
                  onSchedulePrayer: (prayer) => _openScheduleSheet(
                    context,
                    ref,
                    stats,
                    focusPrayer: prayer,
                  ),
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

  Future<void> _openScheduleSheet(
    BuildContext context,
    WidgetRef ref,
    PrayerStats stats, {
    PrayerName? focusPrayer,
  }) async {
    try {
      final settings = await ref.read(prayerSettingsControllerProvider.future);
      if (!context.mounted) return;
      final schedule = resolveDailyPrayerSchedule(settings, DateTime.now());

      final result = await showSchedulePrayersSheet(
        context,
        schedule: schedule,
        settings: settings,
        stats: stats,
        focusPrayer: focusPrayer,
      );
      if (result == null || result.slots.isEmpty || !context.mounted) return;

      final created = await ref
          .read(prayerGeneratorControllerProvider.notifier)
          .scheduleTodayCards(
            slots: result.slots,
            rememberPreferredTimes: result.rememberPreferredTimes,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              created == 0
                  ? 'Selected prayer cards already exist for today.'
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
    required this.onScheduleAll,
    required this.onSchedulePrayer,
    required this.onOpenSettings,
  });

  final PrayerStats stats;
  final DailyPrayerTimes? schedule;
  final bool isAutoMode;
  final bool generating;
  final VoidCallback onScheduleAll;
  final ValueChanged<PrayerName> onSchedulePrayer;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allDone = stats.completedAllFiveToday;
    final doneCount = stats.todayCompletedCount;
    final allScheduled = stats.allFiveScheduledToday;
    final sunrise = schedule?.sunrise;
    final dateLabel = DateFormat('EEEE, MMM d').format(stats.today);
    final subtitle = sunrise != null
        ? '$dateLabel • Sunrise ${sunrise.to12HourString()}'
        : dateLabel;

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
                        subtitle,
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
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.5,
                  ),
                ),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < PrayerName.values.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 12,
                        endIndent: 12,
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    _PrayerScheduleRow(
                      prayer: PrayerName.values[i],
                      status: stats.todayStatusByPrayer[PrayerName.values[i]],
                      todayCard: stats.todayCardByPrayer[PrayerName.values[i]],
                      window: schedule?.windowFor(PrayerName.values[i]),
                      onSchedule: generating
                          ? null
                          : () => onSchedulePrayer(PrayerName.values[i]),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (allScheduled)
              FilledButton.tonalIcon(
                onPressed: null,
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: const Text('All 5 prayers scheduled for today'),
              )
            else
              FilledButton.icon(
                onPressed: generating ? null : onScheduleAll,
                icon: generating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.event_available_outlined),
                label: Text(
                  generating
                      ? 'Scheduling prayer cards…'
                      : "Schedule today's prayers",
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PrayerScheduleRow extends StatelessWidget {
  const _PrayerScheduleRow({
    required this.prayer,
    required this.status,
    required this.todayCard,
    required this.window,
    required this.onSchedule,
  });

  final PrayerName prayer;
  final CardStatus? status;
  final DayCard? todayCard;
  final PrayerWindow? window;
  final VoidCallback? onSchedule;

  String _formatPerformSlot(DayCard card) {
    final s = card.startTime;
    final e = card.endTime;
    if (s != null && e != null) {
      return '${s.to12HourString()} – ${e.to12HourString()}';
    }
    if (s != null) return s.to12HourString();
    return 'Scheduled';
  }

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

    return InkWell(
      onTap: todayCard == null ? onSchedule : null,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    prayer.displayName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: status == null
                          ? theme.colorScheme.onSurface
                          : null,
                    ),
                  ),
                  if (window != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      window!.format12Hour(),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (todayCard != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.schedule_outlined, size: 12, color: color),
                    const SizedBox(width: 4),
                    Text(
                      _formatPerformSlot(todayCard!),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.add_rounded,
                      size: 14,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      'Pick time',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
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
                'Schedule prayer cards and tick them off in Today to start '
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
