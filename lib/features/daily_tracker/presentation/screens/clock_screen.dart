import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/core/constants/route_paths.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_day_view.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
import 'package:life_tracker/features/daily_tracker/presentation/widgets/card_form_sheet.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:life_tracker/shared/widgets/settings_action_button.dart';
import 'package:material_ui/material_ui.dart';

/// Dedicated bottom-navigation tab for the full-size 24-hour braided visual
/// clock, synchronized with [selectedDateProvider] and
/// [dailyCardsControllerProvider].
class ClockScreen extends ConsumerWidget {
  const ClockScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDate = ref.watch(selectedDateProvider);
    final cardsAsync = ref.watch(dailyCardsControllerProvider);
    final tagsAsync = ref.watch(tagCatalogProvider);
    final allTags = tagsAsync.value ?? const <Tag>[];
    final tagTree = TagTree(allTags);
    final isToday = selectedDate == dateOnly(DateTime.now());
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('24h Clock'),
        actions: [
          IconButton(
            tooltip: 'Tags',
            icon: const Icon(Icons.label_outline_rounded),
            onPressed: () => unawaited(context.push(CoreRoutes.tags)),
          ),
          const SettingsActionButton(),
        ],
      ),
      floatingActionButton: cardsAsync.hasValue
          ? FloatingActionButton(
              heroTag: 'clock_fab',
              tooltip: 'New card',
              onPressed: () => showCardFormSheet(
                context,
                date: selectedDate,
                allTags: allTags,
              ),
              child: const Icon(Icons.add_rounded, size: 26),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Previous day',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () =>
                      ref.read(selectedDateProvider.notifier).previousDay(),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () async {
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
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 15,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              DateFormat('EEE, MMM d, y').format(selectedDate),
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!isToday)
                  TextButton(
                    onPressed: () =>
                        ref.read(selectedDateProvider.notifier).goToToday(),
                    child: const Text('Today'),
                  ),
                IconButton(
                  tooltip: 'Next day',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () =>
                      ref.read(selectedDateProvider.notifier).nextDay(),
                ),
              ],
            ),
          ),
          Expanded(
            child: cardsAsync.when(
              loading: () => const LoadingView(label: 'Loading 24h clock…'),
              error: (error, _) => ErrorRetryView(
                error: error,
                onRetry: () {
                  unawaited(
                    ref.read(dailyCardsControllerProvider.notifier).refresh(),
                  );
                  ref.invalidate(tagCatalogProvider);
                },
              ),
              data: (cards) => RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(tagCatalogProvider);
                  await ref
                      .read(dailyCardsControllerProvider.notifier)
                      .refresh();
                },
                child: const Clock24hDayView().buildView(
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
                  onDuplicateCard: (card) => _duplicateCard(context, ref, card),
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
