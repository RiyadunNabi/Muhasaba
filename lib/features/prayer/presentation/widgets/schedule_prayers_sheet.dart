import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_stats.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:material_ui/material_ui.dart';

/// Selection returned by [showSchedulePrayersSheet].
class SchedulePrayersResult {
  const SchedulePrayersResult({
    required this.slots,
    required this.rememberPreferredTimes,
  });

  final List<PrayerSlotInput> slots;
  final bool rememberPreferredTimes;
}

/// Opens a modal bottom sheet displaying each prayer's valid waqt window
/// (`start – end`) and letting the user manually choose when they will perform
/// each prayer before adding cards to Today.
Future<SchedulePrayersResult?> showSchedulePrayersSheet(
  BuildContext context, {
  required DailyPrayerTimes schedule,
  required PrayerSettings settings,
  required PrayerStats stats,
  PrayerName? focusPrayer,
}) {
  return showModalBottomSheet<SchedulePrayersResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _SchedulePrayersSheet(
      schedule: schedule,
      settings: settings,
      stats: stats,
      focusPrayer: focusPrayer,
    ),
  );
}

class _SchedulePrayersSheet extends StatefulWidget {
  const _SchedulePrayersSheet({
    required this.schedule,
    required this.settings,
    required this.stats,
    this.focusPrayer,
  });

  final DailyPrayerTimes schedule;
  final PrayerSettings settings;
  final PrayerStats stats;
  final PrayerName? focusPrayer;

  @override
  State<_SchedulePrayersSheet> createState() => _SchedulePrayersSheetState();
}

class _SchedulePrayersSheetState extends State<_SchedulePrayersSheet> {
  late final Map<PrayerName, bool> _selected;
  late final Map<PrayerName, ClockTime> _performStart;
  late final Map<PrayerName, ClockTime> _performEnd;
  late bool _rememberTimes;

  @override
  void initState() {
    super.initState();
    _selected = {};
    _performStart = {};
    _performEnd = {};
    _rememberTimes = widget.settings.mode == 'auto';

    final duration = widget.settings.defaultDurationMin;

    for (final prayer in PrayerName.values) {
      final existingCard = widget.stats.todayCardByPrayer[prayer];
      final alreadyAdded = existingCard != null;
      final window = widget.schedule.windowFor(prayer);

      if (alreadyAdded) {
        _selected[prayer] = false;
      } else if (widget.focusPrayer != null) {
        _selected[prayer] = prayer == widget.focusPrayer;
      } else {
        _selected[prayer] = true;
      }

      // Pick a sensible initial performing start time:
      // In Auto mode, reuse the user's saved preferred performing time if it
      // still falls inside today's valid waqt window; otherwise start at waqt
      // start.
      final savedPref = widget.settings.times[prayer];
      final ClockTime start;
      if (widget.settings.mode == 'auto' &&
          savedPref != null &&
          (window == null || window.contains(savedPref))) {
        start = savedPref;
      } else {
        start =
            window?.start ??
            widget.schedule.times[prayer] ??
            savedPref ??
            const ClockTime(hour: 12, minute: 0);
      }

      final endTotal = (start.totalMinutes + duration).clamp(0, 23 * 60 + 59);
      final end = ClockTime(hour: endTotal ~/ 60, minute: endTotal % 60);

      _performStart[prayer] = start;
      _performEnd[prayer] = end;
    }
  }

  List<PrayerName> get _unscheduledPrayers => [
    for (final p in PrayerName.values)
      if (widget.stats.todayCardByPrayer[p] == null) p,
  ];

  List<PrayerName> get _selectedPrayers => [
    for (final p in PrayerName.values)
      if (_selected[p] == true && widget.stats.todayCardByPrayer[p] == null) p,
  ];

  bool get _hasInvalidRange {
    for (final p in _selectedPrayers) {
      if (_performEnd[p]!.totalMinutes < _performStart[p]!.totalMinutes) {
        return true;
      }
    }
    return false;
  }

  Future<void> _pickStart(PrayerName prayer) async {
    final currentStart = _performStart[prayer]!;
    final currentEnd = _performEnd[prayer]!;
    final currentDur = currentEnd.totalMinutes - currentStart.totalMinutes;
    final durToKeep = currentDur > 0
        ? currentDur
        : widget.settings.defaultDurationMin;

    final picked = await showTimePicker(
      context: context,
      helpText: '${prayer.displayName} performing start',
      initialTime: TimeOfDay(
        hour: currentStart.hour,
        minute: currentStart.minute,
      ),
    );
    if (picked == null || !mounted) return;

    final nextStart = ClockTime(hour: picked.hour, minute: picked.minute);
    final nextEndTotal = (nextStart.totalMinutes + durToKeep).clamp(
      0,
      23 * 60 + 59,
    );
    setState(() {
      _selected[prayer] = true;
      _performStart[prayer] = nextStart;
      _performEnd[prayer] = ClockTime(
        hour: nextEndTotal ~/ 60,
        minute: nextEndTotal % 60,
      );
    });
  }

  Future<void> _pickEnd(PrayerName prayer) async {
    final currentEnd = _performEnd[prayer]!;
    final picked = await showTimePicker(
      context: context,
      helpText: '${prayer.displayName} performing end',
      initialTime: TimeOfDay(hour: currentEnd.hour, minute: currentEnd.minute),
    );
    if (picked == null || !mounted) return;

    setState(() {
      _selected[prayer] = true;
      _performEnd[prayer] = ClockTime(hour: picked.hour, minute: picked.minute);
    });
  }

  void _toggleAll() {
    final unscheduled = _unscheduledPrayers;
    final allSelected =
        unscheduled.isNotEmpty &&
        unscheduled.every((p) => _selected[p] == true);
    setState(() {
      for (final p in unscheduled) {
        _selected[p] = !allSelected;
      }
    });
  }

  void _submit() {
    final chosen = _selectedPrayers;
    if (chosen.isEmpty || _hasInvalidRange) return;
    final slots = [
      for (final prayer in chosen)
        PrayerSlotInput(
          prayer: prayer,
          performStart: _performStart[prayer]!,
          performEnd: _performEnd[prayer]!,
          window: widget.schedule.windowFor(prayer),
        ),
    ];
    Navigator.of(context).pop(
      SchedulePrayersResult(
        slots: slots,
        rememberPreferredTimes: _rememberTimes,
      ),
    );
  }

  String _formatDuration(ClockTime start, ClockTime end) {
    final mins = end.totalMinutes - start.totalMinutes;
    if (mins <= 0) return '0m';
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;
    final selectedCount = _selectedPrayers.length;
    final unscheduled = _unscheduledPrayers;
    final allUnscheduledSelected =
        unscheduled.isNotEmpty &&
        unscheduled.every((p) => _selected[p] == true);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Schedule today's prayers",
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Pick when you will perform each prayer. The waqt '
                        'start & end times will also appear on your daily card.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (unscheduled.length > 1)
                  TextButton(
                    onPressed: _toggleAll,
                    child: Text(
                      allUnscheduledSelected ? 'Clear' : 'Select all',
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final prayer in PrayerName.values) ...[
                      _PrayerSlotCard(
                        prayer: prayer,
                        window: widget.schedule.windowFor(prayer),
                        existingCard: widget.stats.todayCardByPrayer[prayer],
                        selected: _selected[prayer] == true,
                        performStart: _performStart[prayer]!,
                        performEnd: _performEnd[prayer]!,
                        durationLabel: _formatDuration(
                          _performStart[prayer]!,
                          _performEnd[prayer]!,
                        ),
                        onToggle: (value) =>
                            setState(() => _selected[prayer] = value),
                        onPickStart: () => _pickStart(prayer),
                        onPickEnd: () => _pickEnd(prayer),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.settings.mode == 'auto' && unscheduled.isNotEmpty) ...[
              const SizedBox(height: 4),
              CheckboxListTile(
                value: _rememberTimes,
                onChanged: (v) => setState(() => _rememberTimes = v ?? true),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  'Remember performing times for next time',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ] else
              const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: selectedCount == 0 || _hasInvalidRange
                  ? null
                  : _submit,
              icon: const Icon(Icons.event_available_rounded),
              label: Text(
                selectedCount == 0
                    ? 'Select prayers to add'
                    : 'Add $selectedCount prayer '
                          '${selectedCount == 1 ? 'card' : 'cards'}',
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

class _PrayerSlotCard extends StatelessWidget {
  const _PrayerSlotCard({
    required this.prayer,
    required this.window,
    required this.existingCard,
    required this.selected,
    required this.performStart,
    required this.performEnd,
    required this.durationLabel,
    required this.onToggle,
    required this.onPickStart,
    required this.onPickEnd,
  });

  final PrayerName prayer;
  final PrayerWindow? window;
  final DayCard? existingCard;
  final bool selected;
  final ClockTime performStart;
  final ClockTime performEnd;
  final String durationLabel;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;

  String _formatExistingSlot(DayCard card) {
    final s = card.startTime;
    final e = card.endTime;
    if (s != null && e != null) {
      return '${s.to12HourString()} – ${e.to12HourString()}';
    }
    if (s != null) return s.to12HourString();
    return 'Added';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final alreadyAdded = existingCard != null;
    final invalidRange = performEnd.totalMinutes < performStart.totalMinutes;
    final outsideWaqt =
        !alreadyAdded &&
        selected &&
        !invalidRange &&
        window != null &&
        (!window!.contains(performStart) || !window!.contains(performEnd));

    final borderColor = invalidRange && selected
        ? theme.colorScheme.error
        : selected
        ? theme.colorScheme.primary.withValues(alpha: 0.55)
        : theme.colorScheme.outlineVariant.withValues(alpha: 0.6);

    final bgColor = alreadyAdded
        ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35)
        : selected
        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.22)
        : theme.colorScheme.surface;

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      padding: const EdgeInsets.fromLTRB(6, 8, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (alreadyAdded)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF10B981),
                    size: 20,
                  ),
                )
              else
                Checkbox(
                  value: selected,
                  onChanged: (v) => onToggle(v ?? false),
                  visualDensity: VisualDensity.compact,
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          prayer.displayName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: alreadyAdded
                                ? theme.colorScheme.onSurfaceVariant
                                : null,
                          ),
                        ),
                        if (alreadyAdded) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Added • ${_formatExistingSlot(existingCard!)}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: const Color(0xFF10B981),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (window != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Waqt: ${window!.format12Hour()}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!alreadyAdded && selected && !invalidRange)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    durationLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          if (!alreadyAdded) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Perform:',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  OutlinedButton(
                    key: ValueKey('prayer_start_${prayer.name}'),
                    onPressed: onPickStart,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(performStart.to12HourString()),
                  ),
                  Text(
                    '–',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  OutlinedButton(
                    key: ValueKey('prayer_end_${prayer.name}'),
                    onPressed: onPickEnd,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(performEnd.to12HourString()),
                  ),
                ],
              ),
            ),
            if (invalidRange && selected) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  'End time must be after start time.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ] else if (outsideWaqt) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 14,
                      color: Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Outside today\'s waqt window',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFFD97706),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
