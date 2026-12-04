import 'dart:async';
import 'dart:math' as math;

import 'package:life_tracker/core/extensions/color_extensions.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/day_view.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/list_view/list_day_view.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/tag_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Vertical pixel height for one hour on [TimelineDayView].
/// Kept compact (`48 px`) so ~10–11 hours fit on a phone screen at once and
/// scanning an entire day requires minimal scrolling.
const double kTimelineHourHeight = 48.0;

/// Width of the left time-label column (`05:00 AM`, `06:00 AM`, …).
const double kTimelineGutterWidth = 70.0;

/// Top breathing room so the `12:00 AM` label never clips against the viewport.
const double kTimelineTopPadding = 10.0;

/// Formats an integer hour (`0..23`) into a crisp zero-padded 12-hour label
/// such as `05:00 AM`, `06:00 AM`, `12:00 PM`, `11:00 PM`.
String formatTimelineHour(int hour) {
  final h24 = hour % 24;
  final meridiem = h24 < 12 ? 'AM' : 'PM';
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  return '${h12.toString().padLeft(2, '0')}:00 $meridiem';
}

/// Positioned rectangle and side-by-side column assignment for a timed card on
/// [TimelineDayView].
class TimelineCardPlacement {
  const TimelineCardPlacement({
    required this.card,
    required this.top,
    required this.height,
    required this.column,
    required this.columnCount,
  });

  final DayCard card;
  final double top;
  final double height;
  final int column;
  final int columnCount;

  double get bottom => top + height;
}

/// Computes visual vertical placement and collision-free side-by-side columns
/// for every timed card on the 24-hour vertical grid.
List<TimelineCardPlacement> layoutTimelineCards(
  List<DayCard> timedCards, {
  double hourHeight = kTimelineHourHeight,
}) {
  if (timedCards.isEmpty) return const [];

  final raw = <({DayCard card, double top, double bottom})>[];
  for (final card in timedCards) {
    final start = card.startTime;
    if (start == null) continue;
    final startMins = start.totalMinutes;
    final int endMins;
    final end = card.endTime;
    if (end == null) {
      endMins = math.min(24 * 60, startMins + 30);
    } else if (card.isOvernight) {
      endMins = 24 * 60;
    } else if (end.totalMinutes <= startMins) {
      endMins = math.min(24 * 60, startMins + 20);
    } else {
      endMins = end.totalMinutes;
    }

    final top = (startMins / 60.0) * hourHeight;
    final naturalHeight = ((endMins - startMins) / 60.0) * hourHeight;
    final hasWaqt = parseCardNote(card.note).waqtWindow != null;
    final minHeight = hasWaqt ? 48.0 : 36.0;
    final height = math.max(naturalHeight, minHeight);
    raw.add((card: card, top: top, bottom: top + height));
  }

  raw.sort((a, b) {
    final cmp = a.top.compareTo(b.top);
    if (cmp != 0) return cmp;
    return b.bottom.compareTo(a.bottom);
  });

  // Partition into visually overlapping clusters (connected components) so
  // non-overlapping cards get full width while overlapping cards split cleanly.
  final placements = <TimelineCardPlacement>[];
  var clusterStart = 0;
  while (clusterStart < raw.length) {
    var clusterEnd = clusterStart + 1;
    var clusterMaxBottom = raw[clusterStart].bottom;

    while (clusterEnd < raw.length &&
        raw[clusterEnd].top < clusterMaxBottom - 1.0) {
      if (raw[clusterEnd].bottom > clusterMaxBottom) {
        clusterMaxBottom = raw[clusterEnd].bottom;
      }
      clusterEnd++;
    }

    final cluster = raw.sublist(clusterStart, clusterEnd);
    final colEndBottoms = <double>[];
    final assignedCols = <int>[];

    for (final item in cluster) {
      var colIdx = -1;
      for (var c = 0; c < colEndBottoms.length; c++) {
        if (colEndBottoms[c] <= item.top + 1.0) {
          colIdx = c;
          colEndBottoms[c] = item.bottom;
          break;
        }
      }
      if (colIdx == -1) {
        colIdx = colEndBottoms.length;
        colEndBottoms.add(item.bottom);
      }
      assignedCols.add(colIdx);
    }

    final totalCols = colEndBottoms.length;
    for (var i = 0; i < cluster.length; i++) {
      final item = cluster[i];
      placements.add(
        TimelineCardPlacement(
          card: item.card,
          top: item.top,
          height: item.bottom - item.top,
          column: assignedCols[i],
          columnCount: totalCols,
        ),
      );
    }

    clusterStart = clusterEnd;
  }

  return placements;
}

/// Determines a sensible initial scroll hour (`0..20`) so the user immediately
/// sees their earliest card (or `05:00 AM` on an empty day).
double initialTimelineScrollHour(List<DayCard> timedCards) {
  if (timedCards.isEmpty) return 5.0;
  var earliestMins = 24 * 60;
  for (final c in timedCards) {
    final s = c.startTime;
    if (s != null && s.totalMinutes < earliestMins) {
      earliestMins = s.totalMinutes;
    }
  }
  if (earliestMins >= 24 * 60) return 5.0;
  return (earliestMins / 60.0 - 0.5).clamp(0.0, 20.0);
}

/// Hourly time-based vertical schedule panel (`'timeline'`) showing every hour
/// row (`12:00 AM` … `05:00 AM` … `11:00 PM`) with cards positioned at their
/// exact start time and spanning proportionally across their duration.
class TimelineDayView implements DayView {
  const TimelineDayView();

  @override
  String get id => 'timeline';

  @override
  String get displayName => 'Hourly Timeline';

  @override
  IconData get icon => Icons.view_timeline_outlined;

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
    return _TimelineDayViewBody(
      date: date,
      cards: cards,
      tagTree: tagTree,
      onSetStatus: onSetStatus,
      onEditCard: onEditCard,
      onDuplicateCard: onDuplicateCard,
      onSaveAsTemplate: onSaveAsTemplate,
      onDeleteCard: onDeleteCard,
      onTapGap: onTapGap,
    );
  }
}

class _TimelineDayViewBody extends StatefulWidget {
  const _TimelineDayViewBody({
    required this.date,
    required this.cards,
    required this.tagTree,
    required this.onSetStatus,
    required this.onEditCard,
    required this.onDuplicateCard,
    required this.onSaveAsTemplate,
    required this.onDeleteCard,
    this.onTapGap,
  });

  final DateTime date;
  final List<DayCard> cards;
  final TagTree tagTree;
  final void Function(DayCard card, CardStatus status) onSetStatus;
  final void Function(DayCard card) onEditCard;
  final void Function(DayCard card) onDuplicateCard;
  final void Function(DayCard card) onSaveAsTemplate;
  final void Function(DayCard card) onDeleteCard;
  final void Function(ClockTime start, ClockTime end)? onTapGap;

  @override
  State<_TimelineDayViewBody> createState() => _TimelineDayViewBodyState();
}

class _TimelineDayViewBodyState extends State<_TimelineDayViewBody> {
  late final ScrollController _scrollController;
  Timer? _nowTimer;
  late DateTime _now;
  bool _anytimeExpanded = true;

  List<DayCard> get _timedCards => [
    for (final c in widget.cards)
      if (c.startTime != null) c,
  ];

  List<DayCard> get _untimedCards => [
    for (final c in widget.cards)
      if (c.startTime == null) c,
  ];

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _scrollController = ScrollController(
      initialScrollOffset:
          initialTimelineScrollHour(_timedCards) * kTimelineHourHeight,
    );
    _nowTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void didUpdateWidget(covariant _TimelineDayViewBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date && _scrollController.hasClients) {
      final target =
          (initialTimelineScrollHour(_timedCards) * kTimelineHourHeight).clamp(
            0.0,
            _scrollController.position.maxScrollExtent,
          );
      _scrollController.jumpTo(target);
    }
  }

  @override
  void dispose() {
    _nowTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleHourTap(int hour) {
    final cb = widget.onTapGap;
    if (cb == null) return;
    final start = ClockTime(hour: hour, minute: 0);
    final end = hour < 23
        ? ClockTime(hour: hour + 1, minute: 0)
        : const ClockTime(hour: 23, minute: 59);
    cb(start, end);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timedCards = _timedCards;
    final untimedCards = _untimedCards;
    final placements = layoutTimelineCards(timedCards);
    final isToday = dateOnly(widget.date) == dateOnly(_now);
    final nowHour = _now.hour + _now.minute / 60.0;
    const totalGridHeight = kTimelineTopPadding + 24 * kTimelineHourHeight + 96;

    return Column(
      children: [
        if (untimedCards.isNotEmpty)
          _AnytimeTray(
            cards: untimedCards,
            tagTree: widget.tagTree,
            expanded: _anytimeExpanded,
            onToggleExpanded: () =>
                setState(() => _anytimeExpanded = !_anytimeExpanded),
            onSetStatus: widget.onSetStatus,
            onEditCard: widget.onEditCard,
            onDuplicateCard: widget.onDuplicateCard,
            onSaveAsTemplate: widget.onSaveAsTemplate,
            onDeleteCard: widget.onDeleteCard,
          ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: totalGridHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const laneLeft = kTimelineGutterWidth;
                  const laneRightPad = 10.0;
                  final laneWidth = math.max(
                    120.0,
                    constraints.maxWidth - laneLeft - laneRightPad,
                  );

                  return Stack(
                    children: [
                      // Vertical divider separating time gutter from schedule lane.
                      Positioned(
                        left: laneLeft - 1,
                        top: kTimelineTopPadding,
                        height: 24 * kTimelineHourHeight,
                        width: 1,
                        child: ColoredBox(
                          color: theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),

                      // 24 hourly rows (`12:00 AM` .. `11:00 PM`) with tappable lanes.
                      for (var h = 0; h < 24; h++) ...[
                        Positioned(
                          left: 0,
                          right: 0,
                          top: kTimelineTopPadding + h * kTimelineHourHeight,
                          height: kTimelineHourHeight,
                          child: _HourSlotRow(
                            hour: h,
                            isCurrentHour: isToday && _now.hour == h,
                            onTap: widget.onTapGap == null
                                ? null
                                : () => _handleHourTap(h),
                          ),
                        ),
                      ],

                      // Subtle closing hairline at midnight (`24:00`).
                      Positioned(
                        left: laneLeft,
                        right: laneRightPad,
                        top: kTimelineTopPadding + 24 * kTimelineHourHeight,
                        height: 1,
                        child: ColoredBox(
                          color: theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),

                      // Positioned schedule cards.
                      for (final p in placements)
                        () {
                          const colGap = 4.0;
                          final cardWidth =
                              (laneWidth - colGap * (p.columnCount - 1)) /
                              p.columnCount;
                          final left =
                              laneLeft + 6.0 + p.column * (cardWidth + colGap);
                          final effectiveWidth = math.max(
                            48.0,
                            cardWidth - (p.column == 0 ? 6.0 : 0.0),
                          );
                          final boxHeight = math.max(34.0, p.height - 2.0);
                          return Positioned(
                            left: left,
                            top: kTimelineTopPadding + p.top + 1.0,
                            width: effectiveWidth,
                            height: boxHeight,
                            child: _TimelineCardBlock(
                              card: p.card,
                              height: boxHeight,
                              narrow: p.columnCount > 1,
                              tagTree: widget.tagTree,
                              onSetStatus: (status) =>
                                  widget.onSetStatus(p.card, status),
                              onEdit: () => widget.onEditCard(p.card),
                              onDuplicate: () => widget.onDuplicateCard(p.card),
                              onSaveAsTemplate: () =>
                                  widget.onSaveAsTemplate(p.card),
                              onDelete: () => widget.onDeleteCard(p.card),
                            ),
                          );
                        }(),

                      // Live current-time indicator line when viewing Today.
                      if (isToday)
                        Positioned(
                          left: laneLeft - 5,
                          right: laneRightPad,
                          top:
                              kTimelineTopPadding +
                              nowHour * kTimelineHourHeight -
                              4.5,
                          child: IgnorePointer(
                            child: Row(
                              children: [
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Expanded(
                                  child: Container(
                                    height: 1.8,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HourSlotRow extends StatelessWidget {
  const _HourSlotRow({
    required this.hour,
    required this.isCurrentHour,
    this.onTap,
  });

  final int hour;
  final bool isCurrentHour;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = formatTimelineHour(hour);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: kTimelineGutterWidth,
          child: Transform.translate(
            offset: const Offset(0, -7),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                label,
                textAlign: TextAlign.right,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  fontWeight: isCurrentHour ? FontWeight.w700 : FontWeight.w500,
                  color: isCurrentHour
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Semantics(
            label: 'Schedule at $label',
            button: onTap != null,
            child: InkWell(
              key: ValueKey('timeline_hour_$hour'),
              onTap: onTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 1,
                    margin: const EdgeInsets.only(right: 10),
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.55,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    height: 0.7,
                    margin: const EdgeInsets.only(right: 10),
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.20,
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

enum _TimelineCardAction {
  toggleDone,
  skip,
  edit,
  duplicate,
  saveAsTemplate,
  delete,
}

class _TimelineCardBlock extends StatelessWidget {
  const _TimelineCardBlock({
    required this.card,
    required this.height,
    required this.narrow,
    required this.tagTree,
    required this.onSetStatus,
    required this.onEdit,
    required this.onDuplicate,
    required this.onSaveAsTemplate,
    required this.onDelete,
  });

  final DayCard card;
  final double height;
  final bool narrow;
  final TagTree tagTree;
  final ValueChanged<CardStatus> onSetStatus;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onSaveAsTemplate;
  final VoidCallback onDelete;

  String _formatTimeRange() {
    final s = card.startTime;
    final e = card.endTime;
    if (s != null && e != null) {
      final range = '${s.to12HourString()} – ${e.to12HourString()}';
      return card.isOvernight ? '$range (+1d)' : range;
    }
    if (s != null) return s.to12HourString();
    if (e != null) return 'Until ${e.to12HourString()}';
    return '';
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
    final isDark = theme.brightness == Brightness.dark;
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
    final isSingleRow = height < 44.0;
    final showInlineTime =
        !narrow &&
        timeRange.isNotEmpty &&
        (isSingleRow || (height < 64.0 && parsedNote.waqtWindow != null));

    final cardFill = isSkipped
        ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
        : Color.alphaBlend(
            accent.withValues(
              alpha: isDone ? (isDark ? 0.10 : 0.06) : (isDark ? 0.18 : 0.11),
            ),
            theme.colorScheme.surface,
          );

    return Dismissible(
      key: ValueKey('timeline_swipe_${card.id}'),
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.25,
        DismissDirection.endToStart: 0.25,
      },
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
          color: const Color(0xFF10B981).withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.centerLeft,
        child: Icon(
          isDone ? Icons.undo_rounded : Icons.check_circle_rounded,
          size: 18,
          color: const Color(0xFF10B981),
        ),
      ),
      secondaryBackground: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.secondary.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.centerRight,
        child: Icon(
          isSkipped ? Icons.undo_rounded : Icons.skip_next_rounded,
          size: 18,
          color: theme.colorScheme.secondary,
        ),
      ),
      child: Material(
        color: cardFill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isSkipped
                ? theme.colorScheme.outlineVariant
                : accent.withValues(alpha: isDone ? 0.28 : 0.48),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onEdit,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 4.5,
                color: isSkipped
                    ? theme.colorScheme.outlineVariant
                    : accent.withValues(alpha: isDone ? 0.45 : 1.0),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    4,
                    isSingleRow ? 2 : 3,
                    2,
                    isSingleRow ? 2 : 3,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: isSingleRow
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 26,
                            height: 22,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              tooltip: isDone ? 'Mark pending' : 'Mark done',
                              onPressed: () => onSetStatus(
                                isDone ? CardStatus.pending : CardStatus.done,
                              ),
                              icon: Icon(
                                isDone
                                    ? Icons.check_circle_rounded
                                    : (isSkipped
                                          ? Icons.remove_circle_outline_rounded
                                          : Icons
                                                .radio_button_unchecked_rounded),
                                size: 17,
                                color: isDone
                                    ? accent
                                    : (isSkipped
                                          ? theme.colorScheme.outline
                                          : theme.colorScheme.onSurfaceVariant),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              card.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: isSingleRow ? 12.5 : 13,
                                height: 1.1,
                                fontWeight: FontWeight.w700,
                                decoration: isDone
                                    ? TextDecoration.lineThrough
                                    : null,
                                fontStyle: isSkipped ? FontStyle.italic : null,
                                color: (isDone || isSkipped)
                                    ? theme.colorScheme.onSurfaceVariant
                                    : null,
                              ),
                            ),
                          ),
                          if (showInlineTime) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              flex: 0,
                              child: Text(
                                timeRange,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10.0,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                          SizedBox(
                            width: 26,
                            height: 22,
                            child: PopupMenuButton<_TimelineCardAction>(
                              padding: EdgeInsets.zero,
                              iconSize: 16,
                              tooltip: 'Card actions',
                              onSelected: (action) {
                                switch (action) {
                                  case _TimelineCardAction.toggleDone:
                                    onSetStatus(
                                      isDone
                                          ? CardStatus.pending
                                          : CardStatus.done,
                                    );
                                  case _TimelineCardAction.skip:
                                    onSetStatus(
                                      isSkipped
                                          ? CardStatus.pending
                                          : CardStatus.skipped,
                                    );
                                  case _TimelineCardAction.edit:
                                    onEdit();
                                  case _TimelineCardAction.duplicate:
                                    onDuplicate();
                                  case _TimelineCardAction.saveAsTemplate:
                                    onSaveAsTemplate();
                                  case _TimelineCardAction.delete:
                                    onDelete();
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: _TimelineCardAction.toggleDone,
                                  child: Text(
                                    isDone ? 'Mark pending' : 'Mark done',
                                  ),
                                ),
                                PopupMenuItem(
                                  value: _TimelineCardAction.skip,
                                  child: Text(
                                    isSkipped ? 'Unskip' : 'Mark skipped',
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: _TimelineCardAction.edit,
                                  child: Text('Edit'),
                                ),
                                const PopupMenuItem(
                                  value: _TimelineCardAction.duplicate,
                                  child: Text('Duplicate'),
                                ),
                                const PopupMenuItem(
                                  value: _TimelineCardAction.saveAsTemplate,
                                  child: Text('Save as template'),
                                ),
                                const PopupMenuDivider(),
                                PopupMenuItem(
                                  value: _TimelineCardAction.delete,
                                  child: Text(
                                    'Delete',
                                    style: TextStyle(
                                      color: theme.colorScheme.error,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (!isSingleRow &&
                          height < 64.0 &&
                          parsedNote.waqtWindow != null) ...[
                        Padding(
                          padding: const EdgeInsets.only(left: 28, top: 1),
                          child: Row(
                            children: [
                              Icon(
                                Icons.mosque_outlined,
                                size: 11,
                                color: accent,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  'Waqt: ${parsedNote.waqtWindow}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10.0,
                                    height: 1.1,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (!isSingleRow &&
                          (height >= 64.0 ||
                              parsedNote.waqtWindow == null)) ...[
                        const SizedBox(height: 1),
                        Padding(
                          padding: const EdgeInsets.only(left: 28, right: 4),
                          child: Row(
                            children: [
                              if (timeRange.isNotEmpty) ...[
                                Icon(
                                  Icons.schedule_outlined,
                                  size: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    duration != null && !narrow
                                        ? '$timeRange ($duration)'
                                        : timeRange,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 10.0,
                                      height: 1.1,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                              if (!narrow) ...[
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isUntagged
                                          ? theme
                                                .colorScheme
                                                .surfaceContainerHighest
                                          : accent.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(5),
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
                                          size: 10,
                                          color: isUntagged
                                              ? theme
                                                    .colorScheme
                                                    .onSurfaceVariant
                                              : accent,
                                        ),
                                        const SizedBox(width: 3),
                                        Flexible(
                                          child: Text(
                                            tagPath.isNotEmpty
                                                ? tagPath
                                                : 'Untagged',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  fontSize: 9.5,
                                                  height: 1.1,
                                                  color: isUntagged
                                                      ? theme
                                                            .colorScheme
                                                            .onSurfaceVariant
                                                      : accent,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (height >= 64.0 &&
                            parsedNote.waqtWindow != null) ...[
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.only(left: 28, right: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.mosque_outlined,
                                  size: 11,
                                  color: accent,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'Waqt: ${parsedNote.waqtWindow}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 10.0,
                                      height: 1.1,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (height >= 82.0 && parsedNote.extraNote != null) ...[
                          const SizedBox(height: 2),
                          Padding(
                            padding: const EdgeInsets.only(left: 28, right: 6),
                            child: Text(
                              parsedNote.extraNote!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 10.5,
                                height: 1.1,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Collapsible tray pinned above the 24h grid for untimed ("Anytime") cards so
/// tasks without a fixed hour stay accessible while scrolling the day schedule.
class _AnytimeTray extends StatelessWidget {
  const _AnytimeTray({
    required this.cards,
    required this.tagTree,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onSetStatus,
    required this.onEditCard,
    required this.onDuplicateCard,
    required this.onSaveAsTemplate,
    required this.onDeleteCard,
  });

  final List<DayCard> cards;
  final TagTree tagTree;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final void Function(DayCard card, CardStatus status) onSetStatus;
  final void Function(DayCard card) onEditCard;
  final void Function(DayCard card) onDuplicateCard;
  final void Function(DayCard card) onSaveAsTemplate;
  final void Function(DayCard card) onDeleteCard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onToggleExpanded,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 15,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Anytime (${cards.length})',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 156),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                itemCount: cards.length,
                separatorBuilder: (_, _) => const SizedBox(height: 5),
                itemBuilder: (context, index) {
                  final card = cards[index];
                  return SizedBox(
                    height: 38,
                    child: _TimelineCardBlock(
                      card: card,
                      height: 38,
                      narrow: false,
                      tagTree: tagTree,
                      onSetStatus: (status) => onSetStatus(card, status),
                      onEdit: () => onEditCard(card),
                      onDuplicate: () => onDuplicateCard(card),
                      onSaveAsTemplate: () => onSaveAsTemplate(card),
                      onDelete: () => onDeleteCard(card),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
