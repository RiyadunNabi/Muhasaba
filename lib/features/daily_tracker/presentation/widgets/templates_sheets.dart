import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:material_ui/material_ui.dart';

/// Route path for managing reusable card templates.
const templatesRoutePath = '/templates';

/// Opens a multi-select sheet to instantiate one or more templates on the
/// selected date. Returns how many cards were added (or `null` if cancelled).
Future<int?> showAddFromTemplatesSheet(
  BuildContext context, {
  required List<Tag> allTags,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _AddFromTemplatesSheet(allTags: allTags),
  );
}

class _AddFromTemplatesSheet extends ConsumerStatefulWidget {
  const _AddFromTemplatesSheet({required this.allTags});

  final List<Tag> allTags;

  @override
  ConsumerState<_AddFromTemplatesSheet> createState() =>
      _AddFromTemplatesSheetState();
}

class _AddFromTemplatesSheetState
    extends ConsumerState<_AddFromTemplatesSheet> {
  final Set<String> _selectedIds = {};
  bool _submitting = false;
  String? _error;

  Future<void> _addSelected(List<CardTemplate> allTemplates) async {
    final chosen = [
      for (final t in allTemplates)
        if (_selectedIds.contains(t.id)) t,
    ];
    if (chosen.isEmpty) return;

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final count = await ref
          .read(dailyCardsControllerProvider.notifier)
          .addFromTemplates(chosen);
      if (mounted) Navigator.of(context).pop(count);
    } catch (e) {
      if (mounted) setState(() => _error = mapErrorToFailure(e).message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final templatesAsync = ref.watch(cardTemplatesControllerProvider);
    final tagTree = TagTree(widget.allTags);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: templatesAsync.when(
        loading: () => const SizedBox(
          height: 220,
          child: LoadingView(label: 'Loading templates…'),
        ),
        error: (error, _) => SizedBox(
          height: 260,
          child: ErrorRetryView(
            error: error,
            onRetry: () =>
                ref.read(cardTemplatesControllerProvider.notifier).refresh(),
          ),
        ),
        data: (templates) {
          if (templates.isEmpty) {
            return SizedBox(
              height: 280,
              child: EmptyStateView(
                icon: Icons.bookmarks_outlined,
                title: 'No templates yet',
                subtitle:
                    'Save recurring cards like Breakfast (7:00–7:30) as '
                    'templates so you can add them in one tap.',
                action: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    unawaited(context.push(templatesRoutePath));
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Create templates'),
                ),
              ),
            );
          }

          final allSelected = _selectedIds.length == templates.length;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text('Add from templates', style: theme.textTheme.titleLarge),
                  const Spacer(),
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () {
                            setState(() {
                              if (allSelected) {
                                _selectedIds.clear();
                              } else {
                                _selectedIds.addAll(templates.map((t) => t.id));
                              }
                            });
                          },
                    child: Text(allSelected ? 'Clear all' : 'Select all'),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: templates.length,
                  itemBuilder: (context, index) {
                    final t = templates[index];
                    final checked = _selectedIds.contains(t.id);
                    final timeText = _formatTemplateTime(t);
                    final tagLabel = tagTree.pathLabel(t.tagId);
                    final subtitle = [
                      ?timeText,
                      if (tagLabel.isNotEmpty) tagLabel,
                    ].join(' • ');

                    return CheckboxListTile(
                      value: checked,
                      onChanged: _submitting
                          ? null
                          : (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedIds.add(t.id);
                                } else {
                                  _selectedIds.remove(t.id);
                                }
                              });
                            },
                      title: Text(t.title),
                      subtitle: subtitle.isNotEmpty ? Text(subtitle) : null,
                      contentPadding: EdgeInsets.zero,
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: _submitting
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            unawaited(context.push(templatesRoutePath));
                          },
                    child: const Text('Manage'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _submitting || _selectedIds.isEmpty
                          ? null
                          : () => _addSelected(templates),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _selectedIds.isEmpty
                                  ? 'Select templates'
                                  : 'Add ${_selectedIds.length} '
                                        '${_selectedIds.length == 1 ? 'card' : 'cards'}',
                            ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

String? _formatTemplateTime(CardTemplate t) {
  if (t.defaultStart != null && t.defaultEnd != null) {
    return '${t.defaultStart!.to12HourString()} – ${t.defaultEnd!.to12HourString()}';
  }
  if (t.defaultStart != null) return t.defaultStart!.to12HourString();
  if (t.defaultEnd != null) return 'Until ${t.defaultEnd!.to12HourString()}';
  return null;
}

/// Opens a modal sheet to create or edit a [CardTemplate].
Future<void> showTemplateFormSheet(
  BuildContext context, {
  required List<Tag> allTags,
  CardTemplate? editing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) =>
        _TemplateFormSheet(allTags: allTags, editing: editing),
  );
}

class _TemplateFormSheet extends ConsumerStatefulWidget {
  const _TemplateFormSheet({required this.allTags, this.editing});

  final List<Tag> allTags;
  final CardTemplate? editing;

  @override
  ConsumerState<_TemplateFormSheet> createState() => _TemplateFormSheetState();
}

class _TemplateFormSheetState extends ConsumerState<_TemplateFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  String? _tagId;
  ClockTime? _start;
  ClockTime? _end;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.editing != null;

  List<TagNode> _selectableTags() {
    final active = [
      for (final t in widget.allTags)
        if (!t.isArchived || t.id == widget.editing?.tagId) t,
    ];
    return TagTree(active).flatten();
  }

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _titleController = TextEditingController(text: editing?.title ?? '');
    _start = editing?.defaultStart;
    _end = editing?.defaultEnd;
    final options = _selectableTags();
    _tagId =
        editing?.tagId ?? (options.isNotEmpty ? options.first.tag.id : null);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool isStart}) async {
    final current = isStart ? _start : (_end ?? _start);
    final picked = await showTimePicker(
      context: context,
      initialTime: current != null
          ? TimeOfDay(hour: current.hour, minute: current.minute)
          : const TimeOfDay(hour: 7, minute: 0),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final c = ClockTime(hour: picked.hour, minute: picked.minute);
      if (isStart) {
        _start = c;
      } else {
        _end = c;
      }
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_tagId == null) {
      setState(() => _error = 'Create at least one tag first.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final controller = ref.read(cardTemplatesControllerProvider.notifier);
      if (_isEditing) {
        await controller.updateTemplate(
          widget.editing!.copyWith(
            title: _titleController.text,
            tagId: _tagId,
            defaultStart: () => _start,
            defaultEnd: () => _end,
          ),
        );
      } else {
        await controller.createTemplate(
          CardTemplateDraft(
            tagId: _tagId!,
            title: _titleController.text,
            defaultStart: _start,
            defaultEnd: _end,
          ),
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
    final tagOptions = _selectableTags();
    final validTagIds = {for (final n in tagOptions) n.tag.id};
    final effectiveTagId = _tagId != null && validTagIds.contains(_tagId)
        ? _tagId
        : null;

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
                      _isEditing ? 'Edit template' : 'New template',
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
                      decoration: const InputDecoration(
                        labelText: 'Template title',
                        hintText: 'e.g. Breakfast, Morning Reading',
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
                    DropdownButtonFormField<String>(
                      initialValue: effectiveTagId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Tag'),
                      items: [
                        for (final node in tagOptions)
                          DropdownMenuItem<String>(
                            value: node.tag.id,
                            child: Text(
                              '${'  ' * node.depth}${node.depth > 0 ? '↳ ' : ''}${node.tag.name}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _tagId = value),
                      validator: (value) =>
                          value == null ? 'Please choose a tag.' : null,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _pickTime(isStart: true),
                            icon: const Icon(Icons.schedule_outlined, size: 18),
                            label: Text(
                              _start?.to12HourString() ?? 'Default start',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _pickTime(isStart: false),
                            icon: const Icon(Icons.schedule_outlined, size: 18),
                            label: Text(
                              _end?.to12HourString() ?? 'Default end',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_start != null || _end != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                  _start = null;
                                  _end = null;
                                }),
                          child: const Text('Clear times'),
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving || tagOptions.isEmpty ? null : _submit,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_isEditing ? 'Save changes' : 'Create template'),
            ),
          ],
        ),
      ),
    );
  }
}
