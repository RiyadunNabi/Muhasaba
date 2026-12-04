import 'package:life_tracker/core/extensions/color_extensions.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/day_view.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/tag_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Entries rendered sequentially in [ListDayView].
sealed class TimelineEntry {
  const TimelineEntry();
}

final class TimelineCardEntry extends TimelineEntry {
  const TimelineCardEntry(this.card);
  final DayCard card;
}

final class TimelineGapEntry extends TimelineEntry {
  const TimelineGapEntry({required this.start, required this.end});

  final ClockTime start;
  final ClockTime end;

  int get durationMinutes => end.totalMinutes - start.totalMinutes;
}

final class TimelineSectionLabel extends TimelineEntry {
  const TimelineSectionLabel(this.label);
  final String label;
}

/// Inserts proportional time-gap blocks between chronologically sorted timed
/// cards whenever there is free time between the latest previous end time and
/// the next card's start time.
List<TimelineEntry> buildTimelineEntries(List<DayCard> cards) {
  final entries = <TimelineEntry>[];
  ClockTime? runningMaxEnd;
  int? runningMaxEndMinutes;
  var hasTimedCards = false;
  var addedUntimedHeader = false;

  for (final card in cards) {
    final start = card.startTime;
    final end = card.endTime;

    if (start != null) {
      hasTimedCards = true;
      if (runningMaxEnd != null &&
          runningMaxEndMinutes != null &&
          start.totalMinutes > runningMaxEndMinutes) {
        entries.add(TimelineGapEntry(start: runningMaxEnd, end: start));
      }
      entries.add(TimelineCardEntry(card));

      if (card.isOvernight) {
        // Overnight cards extend past midnight into the next day, so no
        // remaining same-day free gap follows after them.
        runningMaxEnd = null;
        runningMaxEndMinutes = 24 * 60;
      } else {
        final effectiveEnd = end ?? start;
        if (runningMaxEndMinutes == null ||
            effectiveEnd.totalMinutes > runningMaxEndMinutes) {
          runningMaxEnd = effectiveEnd;
          runningMaxEndMinutes = effectiveEnd.totalMinutes;
        }
      }
    } else {
      if (hasTimedCards && !addedUntimedHeader) {
        entries.add(const TimelineSectionLabel('Anytime'));
        addedUntimedHeader = true;
      }
      entries.add(TimelineCardEntry(card));
    }
  }

  return entries;
}

/// Computes visual height for a shaded gap block so larger free-time gaps
/// visibly occupy more space while very long multi-hour gaps remain comfortably
/// scrollable.
///
/// Sample curve:
/// - 15m → ~39 px
/// - 30m → ~52 px
/// - 1h  →  77 px
/// - 2h  →  98 px
/// - 3h  → 119 px
/// - 8h+ → 220 px (cap)
double gapHeightForMinutes(int minutes) {
  if (minutes <= 0) return 0;
  if (minutes <= 60) {
    return 26.0 + minutes * 0.85;
  }
  return (77.0 + (minutes - 60) * 0.35).clamp(77.0, 220.0);
}

String _formatGapDuration(int mins) {
  final h = mins ~/ 60;
  final m = mins % 60;
  if (h > 0 && m > 0) return '${h}h ${m}m';
  if (h > 0) return '${h}h';
  return '${m}m';
}

/// Splits an optional card [rawNote] into an extracted prayer waqt window
/// (from a line starting with `Waqt:`) and any remaining user notes.
({String? waqtWindow, String? extraNote}) parseCardNote(String? rawNote) {
  if (rawNote == null || rawNote.trim().isEmpty) {
    return (waqtWindow: null, extraNote: null);
  }
  String? waqtWindow;
  final remaining = <String>[];
  for (final rawLine in rawNote.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (waqtWindow == null && line.toLowerCase().startsWith('waqt:')) {
      final value = line.substring(5).trim();
      if (value.isNotEmpty) {
        waqtWindow = value;
        continue;
      }
    }
    remaining.add(line);
  }
  return (
    waqtWindow: waqtWindow,
    extraNote: remaining.isEmpty ? null : remaining.join('\n'),
  );
}

/// Chronological list / timeline day view (`'cards_list'`) with
/// proportional shaded time-gap blocks between cards.
class ListDayView implements DayView {
  const ListDayView();

  @override
  String get id => 'cards_list';

  @override
  String get displayName => 'Card List';

  @override
  IconData get icon => Icons.view_agenda_outlined;

  @override
  Widget buildView(
    BuildContext context, {
    required DateTime date,
    required List<DayCard> cards,
    required TagTree tagTree,
    required void Function(DayCard card, CardStatus status) onSetStatus,
    required void Function(DayCard card) onEditCard,
    required void Function(DayCard card) onDuplicateCard,
    required void Function(DayCard card) onSaveAsTemplate,
    required void Function(DayCard card) onDeleteCard,
    void Function(ClockTime start, ClockTime end)? onTapGap,
  }) {
    final entries = buildTimelineEntries(cards);

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        return switch (entries[index]) {
          TimelineCardEntry(:final card) => _DayCardTile(
            card: card,
            tagTree: tagTree,
            onSetStatus: (status) => onSetStatus(card, status),
            onEdit: () => onEditCard(card),
            onDuplicate: () => onDuplicateCard(card),
            onSaveAsTemplate: () => onSaveAsTemplate(card),
            onDelete: () => onDeleteCard(card),
          ),
          TimelineGapEntry() && final gap => _TimeGapBlock(
            gap: gap,
            onTap: onTapGap == null ? null : () => onTapGap(gap.start, gap.end),
          ),
          TimelineSectionLabel(:final label) => Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 2),
            child: Row(
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(child: Divider(height: 1)),
              ],
            ),
          ),
        };
      },
    );
  }
}

class _TimeGapBlock extends StatelessWidget {
  const _TimeGapBlock({required this.gap, this.onTap});

  final TimelineGapEntry gap;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = gapHeightForMinutes(gap.durationMinutes);
    final durationLabel = _formatGapDuration(gap.durationMinutes);
    final rangeLabel =
        '${gap.start.to12HourString()} – ${gap.end.to12HourString()}';

    return Semantics(
      label: '$durationLabel gap from $rangeLabel',
      button: onTap != null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Material(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.42,
          ),
          child: InkWell(
            onTap: onTap,
            child: CustomPaint(
              painter: _DiagonalHatchPainter(
                lineColor: theme.colorScheme.outlineVariant.withValues(
                  alpha: 0.45,
                ),
              ),
              child: Container(
                height: height,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.55,
                    ),
                  ),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.hourglass_empty_rounded,
                        size: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          '$durationLabel gap • $rangeLabel',
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (onTap != null) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.add_rounded,
                          size: 14,
                          color: theme.colorScheme.primary,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints subtle 45-degree diagonal hatching across shaded time-gap blocks.
class _DiagonalHatchPainter extends CustomPainter {
  const _DiagonalHatchPainter({required this.lineColor});

  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;

    const spacing = 12.0;
    for (var x = -size.height; x < size.width + size.height; x += spacing) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DiagonalHatchPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}

enum _CardAction { toggleDone, skip, edit, duplicate, saveAsTemplate, delete }

class _DayCardTile extends StatelessWidget {
  const _DayCardTile({
    required this.card,
    required this.tagTree,
    required this.onSetStatus,
    required this.onEdit,
    required this.onDuplicate,
    required this.onSaveAsTemplate,
    required this.onDelete,
  });

  final DayCard card;
  final TagTree tagTree;
  final ValueChanged<CardStatus> onSetStatus;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onSaveAsTemplate;
  final VoidCallback onDelete;

  String? _formatTimeRange() {
    final start = card.startTime;
    final end = card.endTime;
    if (start != null && end != null) {
      final range = '${start.to12HourString()} – ${end.to12HourString()}';
      return card.isOvernight ? '$range (+1d)' : range;
    }
    if (start != null) return start.to12HourString();
    if (end != null) return 'Until ${end.to12HourString()}';
    return null;
  }

  String? _formatDuration() {
    final mins = card.durationMinutes;
    if (mins == null || mins <= 0) return null;
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tag = tagTree[card.tagId];
    final isUntagged = tag == null || tag.isSystemUntagged;
    final tagPath = isUntagged ? 'Untagged' : tagTree.pathLabel(card.tagId);
    final effectiveIcon = isUntagged ? null : tagTree.effectiveIcon(card.tagId);
    final accent = isUntagged
        ? theme.colorScheme.outline
        : (parseHexColor(tagTree.effectiveColor(card.tagId)) ??
              theme.colorScheme.primary);
    final isDone = card.status == CardStatus.done;
    final isSkipped = card.status == CardStatus.skipped;
    final timeRange = _formatTimeRange();
    final duration = _formatDuration();
    final parsedNote = parseCardNote(card.note);

    return Dismissible(
      key: ValueKey('card_swipe_${card.id}'),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          onSetStatus(isDone ? CardStatus.pending : CardStatus.done);
        } else if (direction == DismissDirection.endToStart) {
          onSetStatus(isSkipped ? CardStatus.pending : CardStatus.skipped);
        }
        return false;
      },
      background: Container(
        decoration: BoxDecoration(
          color: (isDone ? theme.colorScheme.outline : const Color(0xFF10B981))
              .withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isDone ? Icons.undo_rounded : Icons.check_circle_rounded,
              color: isDone
                  ? theme.colorScheme.onSurfaceVariant
                  : const Color(0xFF10B981),
            ),
            const SizedBox(width: 8),
            Text(
              isDone ? 'Mark pending' : 'Done',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: isDone
                    ? theme.colorScheme.onSurfaceVariant
                    : const Color(0xFF10B981),
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        decoration: BoxDecoration(
          color:
              (isSkipped
                      ? theme.colorScheme.outline
                      : theme.colorScheme.secondary)
                  .withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isSkipped ? 'Unskip' : 'Skip',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: isSkipped
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.secondary,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              isSkipped ? Icons.undo_rounded : Icons.skip_next_rounded,
              color: isSkipped
                  ? theme.colorScheme.onSurfaceVariant
                  : theme.colorScheme.secondary,
            ),
          ],
        ),
      ),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onEdit,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 5,
                  color: isSkipped
                      ? theme.colorScheme.outlineVariant
                      : accent.withValues(alpha: isDone ? 0.5 : 1.0),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 10, 4, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconButton(
                          tooltip: isDone ? 'Mark pending' : 'Mark done',
                          onPressed: () => onSetStatus(
                            isDone ? CardStatus.pending : CardStatus.done,
                          ),
                          icon: Icon(
                            isDone
                                ? Icons.check_circle_rounded
                                : (isSkipped
                                      ? Icons.remove_circle_outline_rounded
                                      : Icons.radio_button_unchecked_rounded),
                            color: isDone
                                ? accent
                                : (isSkipped
                                      ? theme.colorScheme.outline
                                      : theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  card.title,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    decoration: isDone
                                        ? TextDecoration.lineThrough
                                        : null,
                                    fontStyle: isSkipped
                                        ? FontStyle.italic
                                        : null,
                                    color: (isDone || isSkipped)
                                        ? theme.colorScheme.onSurfaceVariant
                                        : null,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (timeRange != null)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.schedule_outlined,
                                            size: 14,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            duration != null
                                                ? '$timeRange ($duration)'
                                                : timeRange,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isUntagged
                                            ? theme
                                                  .colorScheme
                                                  .surfaceContainerHighest
                                            : accent.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isUntagged
                                                ? Icons.label_off_outlined
                                                : TagVisuals.iconFor(
                                                    effectiveIcon,
                                                  ),
                                            size: 13,
                                            color: isUntagged
                                                ? theme
                                                      .colorScheme
                                                      .onSurfaceVariant
                                                : accent,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            tagPath.isNotEmpty
                                                ? tagPath
                                                : 'Untagged',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: isUntagged
                                                      ? theme
                                                            .colorScheme
                                                            .onSurfaceVariant
                                                      : accent,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isSkipped)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme
                                              .colorScheme
                                              .surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          'Skipped',
                                          style: theme.textTheme.labelSmall,
                                        ),
                                      ),
                                  ],
                                ),
                                if (parsedNote.waqtWindow != null) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme
                                          .colorScheme
                                          .surfaceContainerHighest
                                          .withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: accent.withValues(alpha: 0.35),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.mosque_outlined,
                                          size: 13,
                                          color: accent,
                                        ),
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            'Waqt: ${parsedNote.waqtWindow}',
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                if (parsedNote.extraNote != null) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    parsedNote.extraNote!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        PopupMenuButton<_CardAction>(
                          tooltip: 'Card actions',
                          onSelected: (action) {
                            switch (action) {
                              case _CardAction.toggleDone:
                                onSetStatus(
                                  isDone ? CardStatus.pending : CardStatus.done,
                                );
                              case _CardAction.skip:
                                onSetStatus(
                                  isSkipped
                                      ? CardStatus.pending
                                      : CardStatus.skipped,
                                );
                              case _CardAction.edit:
                                onEdit();
                              case _CardAction.duplicate:
                                onDuplicate();
                              case _CardAction.saveAsTemplate:
                                onSaveAsTemplate();
                              case _CardAction.delete:
                                onDelete();
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: _CardAction.toggleDone,
                              child: ListTile(
                                leading: Icon(
                                  isDone
                                      ? Icons.undo_rounded
                                      : Icons.check_circle_outline,
                                ),
                                title: Text(
                                  isDone ? 'Mark pending' : 'Mark done',
                                ),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            PopupMenuItem(
                              value: _CardAction.skip,
                              child: ListTile(
                                leading: Icon(
                                  isSkipped
                                      ? Icons.undo_rounded
                                      : Icons.skip_next_outlined,
                                ),
                                title: Text(
                                  isSkipped ? 'Unskip' : 'Mark skipped',
                                ),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            const PopupMenuItem(
                              value: _CardAction.edit,
                              child: ListTile(
                                leading: Icon(Icons.edit_outlined),
                                title: Text('Edit'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            const PopupMenuItem(
                              value: _CardAction.duplicate,
                              child: ListTile(
                                leading: Icon(Icons.copy_outlined),
                                title: Text('Duplicate'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            const PopupMenuItem(
                              value: _CardAction.saveAsTemplate,
                              child: ListTile(
                                leading: Icon(Icons.bookmark_add_outlined),
                                title: Text('Save as template'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            const PopupMenuDivider(),
                            PopupMenuItem(
                              value: _CardAction.delete,
                              child: ListTile(
                                leading: Icon(
                                  Icons.delete_outline,
                                  color: theme.colorScheme.error,
                                ),
                                title: Text(
                                  'Delete',
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                                contentPadding: EdgeInsets.zero,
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
        ),
      ),
    );
  }
}
