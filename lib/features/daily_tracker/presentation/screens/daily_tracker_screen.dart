import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/core/constants/route_paths.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
import 'package:life_tracker/features/daily_tracker/presentation/widgets/card_form_sheet.dart';
import 'package:life_tracker/features/daily_tracker/presentation/widgets/copy_previous_plan_sheet.dart';
import 'package:life_tracker/features/daily_tracker/presentation/widgets/templates_sheets.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:life_tracker/shared/widgets/settings_action_button.dart';
import 'package:material_ui/material_ui.dart';

enum _ToolbarAction { addFromTemplates, manageTemplates }

class DailyTrackerScreen extends ConsumerWidget {
  const DailyTrackerScreen({super.key});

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
    final currentCards = cardsAsync.value ?? const <DayCard>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Muhasaba'),
        actions: [
          if (dayViews.length == 2)
            () {
              final nextView = dayViews.firstWhere(
                (v) => v.id != activeView.id,
                orElse: () => dayViews.first,
              );
              return IconButton(
                tooltip: 'Switch to ${nextView.displayName}',
                visualDensity: VisualDensity.compact,
                icon: Icon(nextView.icon),
                onPressed: () {
                  unawaited(
                    ref
                        .read(preferredDayViewProvider.notifier)
                        .setPreferredView(nextView.id),
                  );
                },
              );
            }()
          else if (dayViews.length > 2)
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
          IconButton(
            tooltip: 'Tags',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.label_outline_rounded),
            onPressed: () => unawaited(context.push(CoreRoutes.tags)),
          ),
          IconButton(
            tooltip: 'Copy previous plan',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.history_rounded),
            onPressed: () => unawaited(
              _openCopyPreviousPlan(context, selectedDate, allTags),
            ),
          ),
          PopupMenuButton<_ToolbarAction>(
            tooltip: 'Day tools',
            icon: const Icon(Icons.auto_awesome_motion_outlined),
            onSelected: (action) {
              switch (action) {
                case _ToolbarAction.addFromTemplates:
                  unawaited(_openAddFromTemplates(context, ref, allTags));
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
          _DateTimeHeroCard(
            date: selectedDate,
            isToday: isToday,
            cards: currentCards,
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
                if (cards.isEmpty && activeView.id != 'timeline') {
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
                                'your templates, or copying a previous plan.',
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
                                  onPressed: () => _openCopyPreviousPlan(
                                    context,
                                    selectedDate,
                                    allTags,
                                  ),
                                  icon: const Icon(Icons.history_rounded),
                                  label: const Text('Copy previous plan'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final viewContent = RefreshIndicator(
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
                );

                if (cards.isEmpty && activeView.id == 'timeline') {
                  return Column(
                    children: [
                      _EmptyTimelineBanner(
                        onCopyPreviousPlan: () => _openCopyPreviousPlan(
                          context,
                          selectedDate,
                          allTags,
                        ),
                        onAddFromTemplates: () =>
                            _openAddFromTemplates(context, ref, allTags),
                      ),
                      Expanded(child: viewContent),
                    ],
                  );
                }

                return viewContent;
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

  Future<void> _openCopyPreviousPlan(
    BuildContext context,
    DateTime targetDate,
    List<Tag> allTags,
  ) async {
    final copied = await showCopyPreviousPlanSheet(
      context,
      targetDate: targetDate,
      allTags: allTags,
    );
    if (copied != null && copied > 0 && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Copied $copied ${copied == 1 ? 'card' : 'cards'} to '
            '${DateFormat('MMM d').format(targetDate)}',
          ),
        ),
      );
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

/// Top dashboard widget card displaying the selected day, date, live local
/// clock, day-stepping controls, and integrated daily completion progress.
class _DateTimeHeroCard extends StatefulWidget {
  const _DateTimeHeroCard({
    required this.date,
    required this.isToday,
    required this.cards,
    required this.onPrevious,
    required this.onNext,
    required this.onPickDate,
    required this.onJumpToday,
  });

  final DateTime date;
  final bool isToday;
  final List<DayCard> cards;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onPickDate;
  final VoidCallback onJumpToday;

  @override
  State<_DateTimeHeroCard> createState() => _DateTimeHeroCardState();
}

class _DateTimeHeroCardState extends State<_DateTimeHeroCard> {
  Timer? _clockTimer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  String _relativeBadge() {
    final today = dateOnly(_now);
    final diff = dateOnly(widget.date).difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == -1) return 'Yesterday';
    if (diff == 1) return 'Tomorrow';
    if (diff < 0) return '${diff.abs()}d ago';
    return 'In ${diff}d';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final dayName = DateFormat('EEEE').format(widget.date);
    final dateText = DateFormat('MMM d, y').format(widget.date);
    final timeMain = DateFormat('h:mm').format(_now);
    final timeMeridiem = DateFormat('a').format(_now);
    final seconds = _now.second.toString().padLeft(2, '0');
    final badge = _relativeBadge();

    final total = widget.cards.length;
    final done = widget.cards.where((c) => c.status == CardStatus.done).length;
    final skipped = widget.cards
        .where((c) => c.status == CardStatus.skipped)
        .length;
    final progress = total == 0 ? 0.0 : done / total;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF102825), Color(0xFF141D2D)]
                : const [Color(0xFFECFDF5), Color(0xFFFFFFFF)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: theme.colorScheme.primary.withValues(
              alpha: isDark ? 0.34 : 0.28,
            ),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: widget.onPickDate,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  dayName,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: widget.isToday
                                      ? theme.colorScheme.primary.withValues(
                                          alpha: 0.16,
                                        )
                                      : theme.colorScheme.secondary.withValues(
                                          alpha: 0.18,
                                        ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  badge,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: widget.isToday
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.secondary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  dateText,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 20,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          timeMain,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          ':$seconds',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          timeMeridiem,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!widget.isToday) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: widget.onJumpToday,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Today',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        _StepDayButton(
                          tooltip: 'Previous day',
                          icon: Icons.chevron_left_rounded,
                          onPressed: widget.onPrevious,
                        ),
                        const SizedBox(width: 4),
                        _StepDayButton(
                          tooltip: 'Next day',
                          icon: Icons.chevron_right_rounded,
                          onPressed: widget.onNext,
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            if (total > 0) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    '$done / $total done',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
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
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: theme.colorScheme.onSurface.withValues(
                    alpha: 0.10,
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

class _StepDayButton extends StatelessWidget {
  const _StepDayButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: Tooltip(
          message: tooltip,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(icon, size: 18),
          ),
        ),
      ),
    );
  }
}

/// Compact quick-action strip shown above the live 24-hour timeline when a day
/// has no cards yet so users can still copy a previous plan, add templates, or
/// tap any hour row directly.
class _EmptyTimelineBanner extends StatelessWidget {
  const _EmptyTimelineBanner({
    required this.onCopyPreviousPlan,
    required this.onAddFromTemplates,
  });

  final VoidCallback onCopyPreviousPlan;
  final VoidCallback onAddFromTemplates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.event_note_outlined,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'No cards planned',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  'Tap any hour to add',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: onCopyPreviousPlan,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                  ),
                  icon: const Icon(Icons.history_rounded, size: 15),
                  label: const Text('Copy previous plan'),
                ),
                OutlinedButton.icon(
                  onPressed: onAddFromTemplates,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                  ),
                  icon: const Icon(Icons.playlist_add_rounded, size: 15),
                  label: const Text('Add from templates'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
