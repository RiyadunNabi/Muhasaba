import 'dart:async';
import 'dart:math' as math;

import 'package:life_tracker/core/extensions/color_extensions.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_geometry.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_painter.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/day_view.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/list_view/list_day_view.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/tag_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Distinct solid colors assigned deterministically to untagged cards on the
/// 24-hour clock so every card block stands out in one solid color.
const _untaggedPalette = [
  Color(0xFF38BDF8), // Sky
  Color(0xFFA78BFA), // Violet
  Color(0xFFFB923C), // Orange
  Color(0xFF34D399), // Emerald
  Color(0xFFF472B6), // Pink
  Color(0xFFFBBF24), // Amber
  Color(0xFF60A5FA), // Blue
  Color(0xFF2DD4BF), // Teal
];

/// Interactive braided 24-hour double-ring visual clock view (`'clock_24h'`).
///
/// - **Outer ring**: Daytime (`6 AM – 6 PM`)
/// - **Inner ring**: Nighttime (`6 PM – 6 AM`)
/// - Smooth over/under crossover at 6 o'clock
/// - Center-to-rim radial spokes marking all 12 hours + compact inner labels
/// - Every scheduled card spans its exact duration in one continuous solid
///   color with its title rendered directly along the arc
class Clock24hDayView implements DayView {
  const Clock24hDayView();

  @override
  String get id => 'clock_24h';

  @override
  String get displayName => '24h Clock';

  @override
  IconData get icon => Icons.donut_large_rounded;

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
    return _Clock24hDayViewBody(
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

class _Clock24hDayViewBody extends StatefulWidget {
  const _Clock24hDayViewBody({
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
  State<_Clock24hDayViewBody> createState() => _Clock24hDayViewBodyState();
}

class _Clock24hDayViewBodyState extends State<_Clock24hDayViewBody> {
  String? _selectedCardId;
  ({ClockTime start, ClockTime end})? _tappedFreeSlot;
  Timer? _nowTimer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _nowTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void didUpdateWidget(covariant _Clock24hDayViewBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date) {
      _selectedCardId = null;
      _tappedFreeSlot = null;
    } else if (_selectedCardId != null &&
        !widget.cards.any((c) => c.id == _selectedCardId)) {
      _selectedCardId = null;
    }
  }

  @override
  void dispose() {
    _nowTimer?.cancel();
    super.dispose();
  }

  List<ClockCardSlice> _buildSlices(ThemeData theme) {
    final slices = <ClockCardSlice>[];
    var untaggedIdx = 0;

    for (final card in widget.cards) {
      final spans = clockSpansForCard(card);
      if (spans.isEmpty) continue;

      final tag = widget.tagTree[card.tagId];
      final isUntagged = tag == null || tag.isSystemUntagged;
      final Color color;
      if (!isUntagged) {
        color =
            parseHexColor(widget.tagTree.effectiveColor(card.tagId)) ??
            theme.colorScheme.primary;
      } else {
        color = _untaggedPalette[untaggedIdx % _untaggedPalette.length];
        untaggedIdx++;
      }

      slices.add(ClockCardSlice(card: card, color: color, spans: spans));
    }
    return slices;
  }

  void _handleDialTap(
    Offset localPosition,
    double dialSize,
    List<ClockCardSlice> slices,
  ) {
    final center = Offset(dialSize / 2.0, dialSize / 2.0);
    final dx = localPosition.dx - center.dx;
    final dy = localPosition.dy - center.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    final angle = math.atan2(dy, dx);
    final geo = Clock24hGeometry.forRadius(dialSize / 2.0);

    final tappedHour = geo.hitTestHour(
      distanceFromCenter: dist,
      angleRadians: angle,
    );
    if (tappedHour == null) {
      setState(() {
        _selectedCardId = null;
        _tappedFreeSlot = null;
      });
      return;
    }

    // Check matching card slices (prefer the top-most slice at tappedHour).
    ClockCardSlice? hit;
    for (final slice in slices.reversed) {
      if (slice.spans.any((s) => s.containsHour(tappedHour))) {
        hit = slice;
        break;
      }
    }

    if (hit != null) {
      setState(() {
        _tappedFreeSlot = null;
        _selectedCardId = _selectedCardId == hit!.card.id ? null : hit.card.id;
      });
      return;
    }

    // Tapped an empty slot on the 24h ring → suggest a clean 1-hour slot
    // rounded to the nearest 15 minutes.
    final roundedMins = ((tappedHour * 60).round() ~/ 15) * 15 % (24 * 60);
    final endMins = (roundedMins + 60).clamp(0, 23 * 60 + 59);
    setState(() {
      _selectedCardId = null;
      _tappedFreeSlot = (
        start: ClockTime(hour: roundedMins ~/ 60, minute: roundedMins % 60),
        end: ClockTime(hour: endMins ~/ 60, minute: endMins % 60),
      );
    });
  }

  String _formatDuration(int totalMinutes) {
    if (totalMinutes <= 0) return '0m';
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  String _formatCardRange(DayCard card) {
    final s = card.startTime;
    final e = card.endTime;
    if (s != null && e != null) {
      final base = '${s.to12HourString()} – ${e.to12HourString()}';
      return card.isOvernight ? '$base (+1d)' : base;
    }
    if (s != null) return s.to12HourString();
    if (e != null) return 'Until ${e.to12HourString()}';
    return 'Anytime';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final slices = _buildSlices(theme);
    final sliceById = {for (final s in slices) s.card.id: s};
    final selectedSlice = _selectedCardId == null
        ? null
        : sliceById[_selectedCardId!];

    final timedCards = [
      for (final c in widget.cards)
        if (c.startTime != null) c,
    ];
    final totalMinutes = timedCards.fold<int>(
      0,
      (sum, c) => sum + (c.durationMinutes ?? 0),
    );
    final isToday = dateOnly(widget.date) == dateOnly(_now);
    final currentHour = isToday ? _now.hour + _now.minute / 60.0 : null;
    final canvasBg = theme.scaffoldBackgroundColor;

    return LayoutBuilder(
      builder: (context, viewport) {
        final availWidth = viewport.maxWidth - 12.0;
        final availHeight = viewport.hasBoundedHeight
            ? viewport.maxHeight - 72.0
            : 440.0;
        final dialSize = math
            .min(availWidth, math.min(availHeight, 440.0))
            .clamp(240.0, 440.0);

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 96),
          children: [
            Center(
              child: GestureDetector(
                key: const ValueKey('clock_24h_dial'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) =>
                    _handleDialTap(details.localPosition, dialSize, slices),
                child: SizedBox(
                  width: dialSize,
                  height: dialSize,
                  child: CustomPaint(
                    size: Size.square(dialSize),
                    painter: Clock24hPainter(
                      slices: slices,
                      canvasColor: canvasBg,
                      trackColor: isDark
                          ? const Color(0xFF1A2233)
                          : const Color(0xFFE6ECF4),
                      trackBorderColor: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.75),
                      majorSpokeColor: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: isDark ? 0.55 : 0.48),
                      minorSpokeColor: theme.colorScheme.outlineVariant
                          .withValues(alpha: isDark ? 0.65 : 0.75),
                      majorLabelColor: theme.colorScheme.onSurface,
                      minorLabelColor: theme.colorScheme.onSurfaceVariant,
                      nowIndicatorColor: theme.colorScheme.primary,
                      selectedCardId: _selectedCardId,
                      currentHour: currentHour,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                spacing: 14,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  _RingLegendChip(
                    icon: Icons.wb_sunny_outlined,
                    color: theme.colorScheme.secondary,
                    label: 'Outer: Day (6 AM – 6 PM)',
                  ),
                  const _RingLegendChip(
                    icon: Icons.bedtime_outlined,
                    color: Color(0xFF818CF8),
                    label: 'Inner: Night (6 PM – 6 AM)',
                  ),
                  if (totalMinutes > 0)
                    _RingLegendChip(
                      icon: Icons.timelapse_rounded,
                      color: theme.colorScheme.primary,
                      label: '${_formatDuration(totalMinutes)} scheduled',
                    ),
                ],
              ),
            ),
            if (selectedSlice != null) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _SelectedClockCardBanner(
                  slice: selectedSlice,
                  tagTree: widget.tagTree,
                  rangeLabel: _formatCardRange(selectedSlice.card),
                  durationLabel: selectedSlice.card.durationMinutes != null
                      ? _formatDuration(selectedSlice.card.durationMinutes!)
                      : null,
                  onSetStatus: (status) =>
                      widget.onSetStatus(selectedSlice.card, status),
                  onEdit: () => widget.onEditCard(selectedSlice.card),
                  onDuplicate: () => widget.onDuplicateCard(selectedSlice.card),
                  onSaveAsTemplate: () =>
                      widget.onSaveAsTemplate(selectedSlice.card),
                  onDelete: () => widget.onDeleteCard(selectedSlice.card),
                  onClose: () => setState(() => _selectedCardId = null),
                ),
              ),
            ] else if (_tappedFreeSlot != null && widget.onTapGap != null) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(
                      Icons.hourglass_empty_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Free time on clock'),
                    subtitle: Text(
                      '${_tappedFreeSlot!.start.to12HourString()} – '
                      '${_tappedFreeSlot!.end.to12HourString()}',
                    ),
                    trailing: FilledButton.tonalIcon(
                      onPressed: () {
                        final slot = _tappedFreeSlot!;
                        setState(() => _tappedFreeSlot = null);
                        widget.onTapGap!(slot.start, slot.end);
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add card'),
                    ),
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  timedCards.isEmpty
                      ? 'Tap any hour on the ring or press + to schedule your day.'
                      : 'Tap any colored block on the ring to inspect or update it.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _RingLegendChip extends StatelessWidget {
  const _RingLegendChip({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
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

enum _SelectedAction { skip, duplicate, saveAsTemplate, delete }

class _SelectedClockCardBanner extends StatelessWidget {
  const _SelectedClockCardBanner({
    required this.slice,
    required this.tagTree,
    required this.rangeLabel,
    required this.durationLabel,
    required this.onSetStatus,
    required this.onEdit,
    required this.onDuplicate,
    required this.onSaveAsTemplate,
    required this.onDelete,
    required this.onClose,
  });

  final ClockCardSlice slice;
  final TagTree tagTree;
  final String rangeLabel;
  final String? durationLabel;
  final ValueChanged<CardStatus> onSetStatus;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onSaveAsTemplate;
  final VoidCallback onDelete;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = slice.card;
    final tag = tagTree[card.tagId];
    final isUntagged = tag == null || tag.isSystemUntagged;
    final isDone = card.status == CardStatus.done;
    final isSkipped = card.status == CardStatus.skipped;
    final parsedNote = parseCardNote(card.note);

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: slice.color.withValues(alpha: 0.65),
          width: 1.4,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: slice.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    card.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: isDone ? 'Mark pending' : 'Mark done',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onSetStatus(
                    isDone ? CardStatus.pending : CardStatus.done,
                  ),
                  icon: Icon(
                    isDone
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: isDone
                        ? slice.color
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  tooltip: 'Edit card',
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 19),
                ),
                PopupMenuButton<_SelectedAction>(
                  tooltip: 'More actions',
                  onSelected: (a) {
                    switch (a) {
                      case _SelectedAction.skip:
                        onSetStatus(
                          isSkipped ? CardStatus.pending : CardStatus.skipped,
                        );
                      case _SelectedAction.duplicate:
                        onDuplicate();
                      case _SelectedAction.saveAsTemplate:
                        onSaveAsTemplate();
                      case _SelectedAction.delete:
                        onDelete();
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _SelectedAction.skip,
                      child: Text(isSkipped ? 'Unskip' : 'Mark skipped'),
                    ),
                    const PopupMenuItem(
                      value: _SelectedAction.duplicate,
                      child: Text('Duplicate'),
                    ),
                    const PopupMenuItem(
                      value: _SelectedAction.saveAsTemplate,
                      child: Text('Save as template'),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: _SelectedAction.delete,
                      child: Text(
                        'Delete',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ],
                ),
                IconButton(
                  tooltip: 'Close selection',
                  visualDensity: VisualDensity.compact,
                  onPressed: onClose,
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  durationLabel != null
                      ? '$rangeLabel ($durationLabel)'
                      : rangeLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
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
                      size: 13,
                      color: slice.color,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isUntagged ? 'Untagged' : tagTree.pathLabel(card.tagId),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: slice.color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (parsedNote.waqtWindow != null) ...[
              const SizedBox(height: 4),
              Text(
                'Waqt: ${parsedNote.waqtWindow}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
