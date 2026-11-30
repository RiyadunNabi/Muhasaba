import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/core/extensions/color_extensions.dart';
import 'package:life_tracker/features/stats/domain/stats_models.dart';
import 'package:life_tracker/features/stats/presentation/providers/stats_providers.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:life_tracker/shared/widgets/settings_action_button.dart';
import 'package:material_ui/material_ui.dart';

class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  final Set<String> _expandedTagIds = {};

  void _toggleTag(String id) {
    setState(() {
      if (!_expandedTagIds.remove(id)) {
        _expandedTagIds.add(id);
      }
    });
  }

  String _rangeLabel(StatsPeriod period, StatsDateRange range) {
    return switch (period) {
      StatsPeriod.daily => DateFormat('EEE, MMM d, y').format(range.start),
      StatsPeriod.weekly =>
        '${DateFormat('MMM d').format(range.start)} – '
            '${DateFormat('MMM d, y').format(range.end)}',
      StatsPeriod.monthly => DateFormat('MMMM y').format(range.start),
    };
  }

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(statsPeriodProvider);
    final anchor = ref.watch(statsAnchorDateProvider);
    final completedOnly = ref.watch(statsCompletedOnlyProvider);
    final statsAsync = ref.watch(generalStatsProvider);
    final range = StatsDateRange.forPeriod(period, anchor);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stats'),
        actions: const [SettingsActionButton()],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            child: SegmentedButton<StatsPeriod>(
              segments: const [
                ButtonSegment(value: StatsPeriod.daily, label: Text('Daily')),
                ButtonSegment(value: StatsPeriod.weekly, label: Text('Weekly')),
                ButtonSegment(
                  value: StatsPeriod.monthly,
                  label: Text('Monthly'),
                ),
              ],
              selected: {period},
              onSelectionChanged: (next) =>
                  ref.read(statsPeriodProvider.notifier).setPeriod(next.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Previous period',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => ref
                      .read(statsAnchorDateProvider.notifier)
                      .shift(period, -1),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: () =>
                        ref.read(statsAnchorDateProvider.notifier).resetToday(),
                    child: Text(
                      _rangeLabel(period, range),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next period',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => ref
                      .read(statsAnchorDateProvider.notifier)
                      .shift(period, 1),
                ),
              ],
            ),
          ),
          Expanded(
            child: statsAsync.when(
              loading: () => const LoadingView(label: 'Calculating stats…'),
              error: (error, _) => ErrorRetryView(
                error: error,
                onRetry: () {
                  ref.invalidate(tagCatalogProvider);
                  ref.invalidate(generalStatsProvider);
                },
              ),
              data: (stats) {
                if (stats.totalCards == 0) {
                  return RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(tagCatalogProvider);
                      ref.invalidate(generalStatsProvider);
                      await ref.read(generalStatsProvider.future);
                    },
                    child: const CustomScrollView(
                      physics: AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverFillRemaining(
                          child: EmptyStateView(
                            icon: Icons.bar_chart_outlined,
                            title: 'No cards in this period',
                            subtitle:
                                'Plan cards with start & end times in Today '
                                'to see time breakdowns and completion rates.',
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(tagCatalogProvider);
                    ref.invalidate(generalStatsProvider);
                    await ref.read(generalStatsProvider.future);
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 32),
                    children: [
                      _CompletionRateCard(stats: stats),
                      const SizedBox(height: 12),
                      _TimeByTagCard(
                        stats: stats,
                        completedOnly: completedOnly,
                        expandedIds: _expandedTagIds,
                        onToggleTag: _toggleTag,
                        onToggleCompletedOnly: (val) => ref
                            .read(statsCompletedOnlyProvider.notifier)
                            .setCompletedOnly(val),
                      ),
                      if (period != StatsPeriod.daily) ...[
                        const SizedBox(height: 12),
                        _DailyHoursChartCard(stats: stats, period: period),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CompletionRateCard extends StatelessWidget {
  const _CompletionRateCard({required this.stats});

  final GeneralStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = (stats.completionRate * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Card completion rate', style: theme.textTheme.titleSmall),
                const Spacer(),
                Text(
                  '$pct%',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: stats.completionRate,
                minHeight: 8,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _CountChip(label: 'Done', count: stats.doneCards),
                _CountChip(label: 'Pending', count: stats.pendingCards),
                _CountChip(label: 'Skipped', count: stats.skippedCards),
                _CountChip(label: 'Total', count: stats.totalCards),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          '$count',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _TimeByTagCard extends StatelessWidget {
  const _TimeByTagCard({
    required this.stats,
    required this.completedOnly,
    required this.expandedIds,
    required this.onToggleTag,
    required this.onToggleCompletedOnly,
  });

  final GeneralStats stats;
  final bool completedOnly;
  final Set<String> expandedIds;
  final ValueChanged<String> onToggleTag;
  final ValueChanged<bool> onToggleCompletedOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timedTags = stats.tagBreakdowns.where((b) => b.minutes > 0).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Time by tag & sub-tag',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                FilterChip(
                  label: Text(completedOnly ? 'Done only' : 'All planned'),
                  selected: completedOnly,
                  onSelected: onToggleCompletedOnly,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (stats.tagBreakdowns.isEmpty)
              Text(
                completedOnly
                    ? 'No completed cards yet in this period.'
                    : 'No cards in this period.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              if (timedTags.isNotEmpty) ...[
                SizedBox(
                  height: 180,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          centerSpaceRadius: 50,
                          sectionsSpace: 2,
                          sections: [
                            for (final item in timedTags)
                              PieChartSectionData(
                                value: item.minutes.toDouble(),
                                color:
                                    parseHexColor(item.colorHex) ??
                                    theme.colorScheme.primary,
                                radius: 28,
                                showTitle: false,
                              ),
                          ],
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatTrackedMinutes(stats.totalMinutes),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'tracked',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              for (final breakdown in stats.tagBreakdowns)
                ..._buildBreakdownRows(
                  context,
                  breakdown,
                  depth: 0,
                  totalMinutes: stats.totalMinutes,
                ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildBreakdownRows(
    BuildContext context,
    TagTimeBreakdown item, {
    required int depth,
    required int totalMinutes,
  }) {
    final theme = Theme.of(context);
    final hasSubTags = item.subTags.isNotEmpty;
    final isExpanded = expandedIds.contains(item.tagId);
    final accent = parseHexColor(item.colorHex) ?? theme.colorScheme.primary;
    final share = totalMinutes > 0 ? item.minutes / totalMinutes : 0.0;

    return [
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: hasSubTags ? () => onToggleTag(item.tagId) : null,
        child: Padding(
          padding: EdgeInsets.fromLTRB(depth * 18.0, 8, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.name,
                      style: depth == 0
                          ? theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            )
                          : theme.textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    item.minutes > 0
                        ? '${formatTrackedMinutes(item.minutes)} (${(share * 100).round()}%)'
                        : '${item.cardCount} ${item.cardCount == 1 ? 'card' : 'cards'}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (hasSubTags) ...[
                    const SizedBox(width: 4),
                    Icon(
                      isExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
              if (item.minutes > 0) ...[
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: share,
                    minHeight: depth == 0 ? 6 : 4,
                    color: accent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      if (hasSubTags && isExpanded)
        for (final child in item.subTags)
          ..._buildBreakdownRows(
            context,
            child,
            depth: depth + 1,
            totalMinutes: totalMinutes,
          ),
    ];
  }
}

class _DailyHoursChartCard extends StatelessWidget {
  const _DailyHoursChartCard({required this.stats, required this.period});

  final GeneralStats stats;
  final StatsPeriod period;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = stats.minutesByDate.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final maxHours = entries
        .map((e) => e.value / 60.0)
        .fold<double>(1.0, (a, b) => a > b ? a : b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tracked hours per day', style: theme.textTheme.titleSmall),
            const SizedBox(height: 16),
            SizedBox(
              height: 170,
              child: BarChart(
                BarChartData(
                  maxY: maxHours * 1.2,
                  gridData: const FlGridData(drawVerticalLine: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        getTitlesWidget: (value, meta) => Text(
                          '${value.toStringAsFixed(value < 10 ? 1 : 0)}h',
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= entries.length) {
                            return const SizedBox.shrink();
                          }
                          final day = entries[idx].key;
                          if (period == StatsPeriod.monthly &&
                              day.day != 1 &&
                              day.day % 5 != 0) {
                            return const SizedBox.shrink();
                          }
                          final label = period == StatsPeriod.weekly
                              ? DateFormat('E').format(day).substring(0, 1)
                              : '${day.day}';
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              label,
                              style: theme.textTheme.labelSmall,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < entries.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: entries[i].value / 60.0,
                            width: period == StatsPeriod.weekly ? 18 : 6,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                            color: theme.colorScheme.primary,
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
