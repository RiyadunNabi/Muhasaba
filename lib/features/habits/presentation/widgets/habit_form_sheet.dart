import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/domain/habit_repository.dart';
import 'package:life_tracker/features/habits/domain/habit_use_cases.dart';
import 'package:life_tracker/features/habits/presentation/providers/habit_providers.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a modal sheet to create a new habit or edit an existing one.
Future<void> showHabitFormSheet(BuildContext context, {Habit? editing}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _HabitFormSheet(editing: editing),
  );
}

class _HabitFormSheet extends ConsumerStatefulWidget {
  const _HabitFormSheet({this.editing});

  final Habit? editing;

  @override
  ConsumerState<_HabitFormSheet> createState() => _HabitFormSheetState();
}

class _HabitFormSheetState extends ConsumerState<_HabitFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late DateTime _startAt;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.editing?.name ?? '');
    _startAt = widget.editing?.currentStartAt ?? DateTime.now();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickStartDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startAt.isAfter(now) ? now : _startAt,
      firstDate: DateTime(2015),
      lastDate: now,
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startAt),
    );
    if (time == null || !mounted) return;

    final combined = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      _startAt = combined.isAfter(DateTime.now()) ? DateTime.now() : combined;
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final controller = ref.read(habitsControllerProvider.notifier);
      if (_isEditing) {
        await controller.updateHabit(
          widget.editing!.copyWith(
            name: _nameController.text,
            currentStartAt: _startAt,
          ),
        );
      } else {
        await controller.createHabit(
          HabitDraft(name: _nameController.text, currentStartAt: _startAt),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = mapErrorToFailure(e).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final formattedStart = DateFormat('EEE, MMM d, y • h:mm a')
        .format(_startAt);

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
            Text(
              _isEditing ? 'Edit habit' : 'Quit a bad habit',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _nameController,
              autofocus: !_isEditing,
              maxLength: HabitRules.maxNameLength,
              decoration: const InputDecoration(
                labelText: 'Habit to abstain from',
                hintText: 'e.g. Scrolling Facebook, Late-night reels',
              ),
              validator: (value) {
                try {
                  HabitRules.validateName(value ?? '');
                  return null;
                } catch (e) {
                  return mapErrorToFailure(e).message;
                }
              },
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: const Text('Streak start date & time'),
              subtitle: Text(formattedStart),
              trailing: TextButton(
                onPressed: _saving ? null : _pickStartDateTime,
                child: const Text('Change'),
              ),
            ),
            const SizedBox(height: 16),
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
                  : Text(_isEditing ? 'Save changes' : 'Start tracking'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Prompts the user to confirm a relapse and optionally leave a note.
/// Returns `true` when the relapse was recorded.
Future<bool> showRelapseDialog(
  BuildContext context,
  WidgetRef ref,
  Habit habit,
) async {
  final noteController = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Log relapse for "${habit.name}"?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Your finished streak will be saved permanently in your history '
            'and the timer will reset to now.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: noteController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Reflection / trigger (optional)',
              hintText: 'What triggered this?',
            ),
          ),
        ],
      ),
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
          child: const Text('Reset timer'),
        ),
      ],
    ),
  );

  final note = noteController.text;
  noteController.dispose();
  if (confirmed != true) return false;

  try {
    await ref
        .read(habitsControllerProvider.notifier)
        .recordRelapse(habit: habit, relapsedAt: DateTime.now(), note: note);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Streak saved. Fresh start for "${habit.name}"!'),
        ),
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
    }
    return false;
  }
}
