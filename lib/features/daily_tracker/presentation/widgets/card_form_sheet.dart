import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_card_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/collapsible_tag_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a modal sheet to create a new card on [date] or edit an existing card.
Future<void> showCardFormSheet(
  BuildContext context, {
  required DateTime date,
  required List<Tag> allTags,
  DayCard? editing,
  ClockTime? initialStartTime,
  ClockTime? initialEndTime,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => CardFormSheet(
      date: date,
      allTags: allTags,
      editing: editing,
      initialStartTime: initialStartTime,
      initialEndTime: initialEndTime,
    ),
  );
}

class CardFormSheet extends ConsumerStatefulWidget {
  const CardFormSheet({
    super.key,
    required this.date,
    required this.allTags,
    this.editing,
    this.initialStartTime,
    this.initialEndTime,
  });

  final DateTime date;
  final List<Tag> allTags;
  final DayCard? editing;
  final ClockTime? initialStartTime;
  final ClockTime? initialEndTime;

  @override
  ConsumerState<CardFormSheet> createState() => _CardFormSheetState();
}

class _CardFormSheetState extends ConsumerState<CardFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _noteController;
  String? _tagId;
  ClockTime? _startTime;
  ClockTime? _endTime;
  late CardStatus _status;
  bool _saving = false;
  String? _errorMessage;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _titleController = TextEditingController(text: editing?.title ?? '');
    _noteController = TextEditingController(text: editing?.note ?? '');
    _startTime = editing?.startTime ?? widget.initialStartTime;
    _endTime = editing?.endTime ?? widget.initialEndTime;
    _status = editing?.status ?? CardStatus.pending;

    // New cards start Untagged (no tag pre-selected). When editing an
    // Untagged card, keep it displayed as Untagged (`null`).
    if (editing != null) {
      final existingTag = TagTree(widget.allTags)[editing.tagId];
      _tagId = (existingTag == null || existingTag.isSystemUntagged)
          ? null
          : editing.tagId;
    } else {
      _tagId = null;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool isStart}) async {
    final current = isStart ? _startTime : (_endTime ?? _startTime);
    final picked = await showTimePicker(
      context: context,
      initialTime: current != null
          ? TimeOfDay(hour: current.hour, minute: current.minute)
          : TimeOfDay.now(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final clock = ClockTime(hour: picked.hour, minute: picked.minute);
      if (isStart) {
        _startTime = clock;
      } else {
        _endTime = clock;
      }
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final controller = ref.read(dailyCardsControllerProvider.notifier);
      final tagIdToSave = _tagId ?? '';
      if (_isEditing) {
        await controller.updateCard(
          widget.editing!.copyWith(
            title: _titleController.text,
            tagId: tagIdToSave,
            startTime: () => _startTime,
            endTime: () => _endTime,
            status: _status,
            note: () => _noteController.text,
          ),
        );
      } else {
        await controller.createCard(
          CardDraft(
            tagId: tagIdToSave,
            cardDate: widget.date,
            title: _titleController.text,
            startTime: _startTime,
            endTime: _endTime,
            status: _status,
            note: _noteController.text,
          ),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = mapErrorToFailure(e).message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _isEditing ? 'Edit card' : 'New card',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: _titleController,
                      autofocus: !_isEditing,
                      maxLength: CardRules.maxTitleLength,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'e.g. Breakfast, Algorithms practice, Fajr',
                      ),
                      validator: (value) {
                        try {
                          CardRules.validateTitle(value ?? '');
                          return null;
                        } catch (e) {
                          return mapErrorToFailure(e).message;
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    CollapsibleTagField(
                      allTags: widget.allTags,
                      selectedTagId: _tagId,
                      enabled: !_saving,
                      includeArchivedId: widget.editing?.tagId,
                      onChanged: (value) => setState(() => _tagId = value),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _TimePickerField(
                            label: 'Start time',
                            value: _startTime,
                            enabled: !_saving,
                            onTap: () => _pickTime(isStart: true),
                            onClear: _startTime == null
                                ? null
                                : () => setState(() => _startTime = null),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _TimePickerField(
                            label: 'End time',
                            value: _endTime,
                            enabled: !_saving,
                            onTap: () => _pickTime(isStart: false),
                            onClear: _endTime == null
                                ? null
                                : () => setState(() => _endTime = null),
                          ),
                        ),
                      ],
                    ),
                    if (_startTime != null &&
                        _endTime != null &&
                        _endTime!.totalMinutes < _startTime!.totalMinutes) ...[
                      const SizedBox(height: 8),
                      _OvernightBadge(start: _startTime!, end: _endTime!),
                    ],
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _noteController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                        hintText: 'Any details or reflection…',
                      ),
                    ),
                    if (_isEditing) ...[
                      const SizedBox(height: 16),
                      Text('Status', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                      SegmentedButton<CardStatus>(
                        segments: const [
                          ButtonSegment(
                            value: CardStatus.pending,
                            label: Text('Pending'),
                          ),
                          ButtonSegment(
                            value: CardStatus.done,
                            label: Text('Done'),
                          ),
                          ButtonSegment(
                            value: CardStatus.skipped,
                            label: Text('Skipped'),
                          ),
                        ],
                        selected: {_status},
                        onSelectionChanged: _saving
                            ? null
                            : (next) => setState(() => _status = next.first),
                      ),
                    ],
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _submit,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_isEditing ? 'Save changes' : 'Create card'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimePickerField extends StatelessWidget {
  const _TimePickerField({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onTap,
    required this.onClear,
  });

  final String label;
  final ClockTime? value;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  value?.to12HourString() ?? 'Optional',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: value == null
                        ? theme.colorScheme.onSurfaceVariant
                        : null,
                  ),
                ),
              ),
            ),
          ),
          if (onClear != null && enabled)
            IconButton(
              tooltip: 'Clear $label',
              icon: const Icon(Icons.close, size: 18),
              visualDensity: VisualDensity.compact,
              onPressed: onClear,
            ),
        ],
      ),
    );
  }
}

class _OvernightBadge extends StatelessWidget {
  const _OvernightBadge({required this.start, required this.end});

  final ClockTime start;
  final ClockTime end;

  String _formatDuration(int mins) {
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mins = ClockTime.durationMinutesBetween(start, end);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.secondary.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.bedtime_outlined,
            size: 15,
            color: theme.colorScheme.secondary,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'Overnight • ${_formatDuration(mins)} (ends next day)',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.secondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
