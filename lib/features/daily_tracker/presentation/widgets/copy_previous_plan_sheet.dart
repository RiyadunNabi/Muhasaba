import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/extensions/color_extensions.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/tag_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a sheet to copy a full day OR individually chosen cards from any
/// previous date onto [targetDate].
///
/// Returns the number of cards copied, or `null` if cancelled.
Future<int?> showCopyPreviousPlanSheet(
  BuildContext context, {
  required DateTime targetDate,
  required List<Tag> allTags,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) =>
        _CopyPreviousPlanSheet(targetDate: targetDate, allTags: allTags),
  );
}

class _CopyPreviousPlanSheet extends ConsumerStatefulWidget {
  const _CopyPreviousPlanSheet({
    required this.targetDate,
    required this.allTags,
  });

  final DateTime targetDate;
  final List<Tag> allTags;

  @override
  ConsumerState<_CopyPreviousPlanSheet> createState() =>
      _CopyPreviousPlanSheetState();
}

class _CopyPreviousPlanSheetState
    extends ConsumerState<_CopyPreviousPlanSheet> {
  late DateTime _sourceDate;
  List<DayCard> _sourceCards = const [];
  final Set<String> _selectedIds = {};
  bool _loading = true;
  bool _copying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final target = dateOnly(widget.targetDate);
    _sourceDate = DateTime(target.year, target.month, target.day - 1);
    unawaited(_loadCardsFor(_sourceDate));
  }

  Future<void> _loadCardsFor(DateTime date) async {
    final normalized = dateOnly(date);
    setState(() {
      _sourceDate = normalized;
      _loading = true;
      _error = null;
    });
    try {
      final cards = await ref
          .read(dailyCardRepositoryProvider)
          .fetchCardsForDate(normalized);
      if (!mounted || _sourceDate != normalized) return;
      setState(() {
        _sourceCards = cards;
        _selectedIds
          ..clear()
          ..addAll(cards.map((c) => c.id));
        _loading = false;
      });
    } catch (e) {
      if (!mounted || _sourceDate != normalized) return;
      setState(() {
        _error = mapErrorToFailure(e).message;
        _loading = false;
      });
    }
  }

  Future<void> _pickSourceDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _sourceDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      await _loadCardsFor(picked);
    }
  }

  Future<void> _copySelected() async {
    final chosen = [
      for (final c in _sourceCards)
        if (_selectedIds.contains(c.id)) c,
    ];
    if (chosen.isEmpty) return;

    setState(() {
      _copying = true;
      _error = null;
    });
    try {
      final count = await ref
          .read(dailyCardsControllerProvider.notifier)
          .copyCardsToSelectedDate(chosen);
      if (mounted) Navigator.of(context).pop(count);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = mapErrorToFailure(e).message;
          _copying = false;
        });
      }
    }
  }

  String? _formatCardTime(DayCard c) {
    final s = c.startTime;
    final e = c.endTime;
    if (s != null && e != null) {
      return '${s.to12HourString()} – ${e.to12HourString()}';
    }
    if (s != null) return s.to12HourString();
    if (e != null) return 'Until ${e.to12HourString()}';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tagTree = TagTree(widget.allTags);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    final target = dateOnly(widget.targetDate);
    final yesterday = DateTime(target.year, target.month, target.day - 1);
    final twoDaysAgo = DateTime(target.year, target.month, target.day - 2);
    final lastWeek = DateTime(target.year, target.month, target.day - 7);
    final allSelected =
        _sourceCards.isNotEmpty && _selectedIds.length == _sourceCards.length;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Copy previous plan', style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(
              'Pick any date and choose the full day or specific cards to copy.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Previous source day',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: _copying
                        ? null
                        : () => unawaited(
                            _loadCardsFor(
                              DateTime(
                                _sourceDate.year,
                                _sourceDate.month,
                                _sourceDate.day - 1,
                              ),
                            ),
                          ),
                  ),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: _copying ? null : _pickSourceDate,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.calendar_month_outlined,
                              size: 16,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                DateFormat('EEE, MMM d, y').format(_sourceDate),
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next source day',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: _copying
                        ? null
                        : () => unawaited(
                            _loadCardsFor(
                              DateTime(
                                _sourceDate.year,
                                _sourceDate.month,
                                _sourceDate.day + 1,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('Yesterday'),
                  selected: _sourceDate == yesterday,
                  visualDensity: VisualDensity.compact,
                  onSelected: _copying
                      ? null
                      : (_) => unawaited(_loadCardsFor(yesterday)),
                ),
                ChoiceChip(
                  label: const Text('2 days ago'),
                  selected: _sourceDate == twoDaysAgo,
                  visualDensity: VisualDensity.compact,
                  onSelected: _copying
                      ? null
                      : (_) => unawaited(_loadCardsFor(twoDaysAgo)),
                ),
                ChoiceChip(
                  label: const Text('Last week'),
                  selected: _sourceDate == lastWeek,
                  visualDensity: VisualDensity.compact,
                  onSelected: _copying
                      ? null
                      : (_) => unawaited(_loadCardsFor(lastWeek)),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_sourceCards.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    Icon(
                      Icons.event_busy_outlined,
                      size: 36,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No cards on ${DateFormat('EEE, MMM d').format(_sourceDate)}',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Pick another date above to copy cards from.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              Row(
                children: [
                  Text(
                    '${_sourceCards.length} ${_sourceCards.length == 1 ? 'card' : 'cards'} found',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _copying
                        ? null
                        : () {
                            setState(() {
                              if (allSelected) {
                                _selectedIds.clear();
                              } else {
                                _selectedIds.addAll(
                                  _sourceCards.map((c) => c.id),
                                );
                              }
                            });
                          },
                    child: Text(allSelected ? 'Clear all' : 'Select all'),
                  ),
                ],
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _sourceCards.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final card = _sourceCards[index];
                    final checked = _selectedIds.contains(card.id);
                    final tag = tagTree[card.tagId];
                    final isUntagged = tag == null || tag.isSystemUntagged;
                    final accent = isUntagged
                        ? theme.colorScheme.onSurfaceVariant
                        : (parseHexColor(tagTree.effectiveColor(card.tagId)) ??
                              theme.colorScheme.primary);
                    final timeText = _formatCardTime(card);
                    final tagLabel = isUntagged
                        ? 'Untagged'
                        : tagTree.pathLabel(card.tagId);

                    return Material(
                      color: checked
                          ? theme.colorScheme.primary.withValues(alpha: 0.08)
                          : theme.colorScheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: checked
                              ? theme.colorScheme.primary.withValues(alpha: 0.4)
                              : theme.colorScheme.outlineVariant.withValues(
                                  alpha: 0.6,
                                ),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: CheckboxListTile(
                        value: checked,
                        onChanged: _copying
                            ? null
                            : (val) {
                                setState(() {
                                  if (val == true) {
                                    _selectedIds.add(card.id);
                                  } else {
                                    _selectedIds.remove(card.id);
                                  }
                                });
                              },
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        title: Text(
                          card.title,
                          style: theme.textTheme.titleSmall,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (timeText != null)
                                Text(
                                  timeText,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isUntagged
                                        ? Icons.label_off_outlined
                                        : TagVisuals.iconFor(
                                            tagTree.effectiveIcon(card.tagId),
                                          ),
                                    size: 12,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    tagLabel,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: accent,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _copying || _loading || _selectedIds.isEmpty
                  ? null
                  : _copySelected,
              icon: _copying
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.content_copy_rounded),
              label: Text(
                _selectedIds.isEmpty
                    ? 'Select cards to copy'
                    : 'Copy ${_selectedIds.length} '
                          '${_selectedIds.length == 1 ? 'card' : 'cards'}',
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
