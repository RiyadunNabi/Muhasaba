import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/extensions/color_extensions.dart';
import 'package:life_tracker/features/tags/domain/tag_repository.dart';
import 'package:life_tracker/features/tags/domain/tag_tree.dart';
import 'package:life_tracker/features/tags/domain/tag_use_cases.dart';
import 'package:life_tracker/features/tags/presentation/providers/tag_providers.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/widgets/tag_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a modal sheet to create a tag/sub-tag or edit an existing one.
Future<void> showTagFormSheet(
  BuildContext context, {
  Tag? editing,
  String? initialParentId,
  required List<Tag> allTags,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => TagFormSheet(
      editing: editing,
      initialParentId: initialParentId,
      allTags: allTags,
    ),
  );
}

class TagFormSheet extends ConsumerStatefulWidget {
  const TagFormSheet({
    super.key,
    this.editing,
    this.initialParentId,
    required this.allTags,
  });

  final Tag? editing;
  final String? initialParentId;
  final List<Tag> allTags;

  @override
  ConsumerState<TagFormSheet> createState() => _TagFormSheetState();
}

class _TagFormSheetState extends ConsumerState<TagFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late String? _parentId;
  late String? _color;
  late String? _icon;
  bool _saving = false;
  String? _errorMessage;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _nameController = TextEditingController(text: editing?.name ?? '');
    _parentId = editing != null ? editing.parentId : widget.initialParentId;
    _color = editing != null
        ? editing.color
        : (_parentId == null ? TagVisuals.colorPalette.first : null);
    _icon = editing?.icon;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  List<TagNode> _allowedParents() {
    final fullTree = TagTree(widget.allTags);
    final activeTags = widget.allTags.where((t) => !t.isArchived).toList();
    final activeTree = TagTree(activeTags);
    final editing = widget.editing;
    return [
      for (final node in activeTree.flatten())
        if (editing == null || fullTree.canMoveUnder(editing.id, node.tag.id))
          node,
    ];
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final controller = ref.read(tagsControllerProvider.notifier);
      if (_isEditing) {
        final updated = widget.editing!.copyWith(
          name: _nameController.text,
          parentId: () => _parentId,
          color: () => _color,
          icon: () => _icon,
        );
        await controller.updateTag(updated);
      } else {
        await controller.createTag(
          TagDraft(
            name: _nameController.text,
            parentId: _parentId,
            color: _color,
            icon: _icon,
          ),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = mapErrorToFailure(e).message;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parents = _allowedParents();
    final validParentIds = {for (final n in parents) n.tag.id};
    final effectiveParentId =
        _parentId != null && validParentIds.contains(_parentId)
        ? _parentId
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
                      _isEditing
                          ? 'Edit tag'
                          : (_parentId != null ? 'New sub-tag' : 'New tag'),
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
                      controller: _nameController,
                      autofocus: !_isEditing,
                      maxLength: TagRules.maxNameLength,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Tag name',
                        hintText: 'e.g. Study, Coding, Fajr',
                      ),
                      validator: (value) {
                        try {
                          TagRules.validateName(value ?? '');
                          return null;
                        } catch (e) {
                          return mapErrorToFailure(e).message;
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      initialValue: effectiveParentId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Parent tag',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          child: Text('None (top-level tag)'),
                        ),
                        for (final node in parents)
                          DropdownMenuItem<String?>(
                            value: node.tag.id,
                            child: Text(
                              '${'  ' * node.depth}${node.depth > 0 ? '↳ ' : ''}${node.tag.name}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _parentId = value),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Text('Color', style: theme.textTheme.titleSmall),
                        const Spacer(),
                        if (_parentId != null)
                          TextButton(
                            onPressed: _saving
                                ? null
                                : () => setState(() => _color = null),
                            child: Text(
                              _color == null
                                  ? 'Inheriting parent color'
                                  : 'Inherit from parent',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final hex in TagVisuals.colorPalette)
                          _ColorSwatch(
                            hex: hex,
                            selected:
                                _color?.toUpperCase() == hex.toUpperCase(),
                            onTap: _saving
                                ? null
                                : () => setState(() => _color = hex),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Text('Icon', style: theme.textTheme.titleSmall),
                        const Spacer(),
                        if (_icon != null)
                          TextButton(
                            onPressed: _saving
                                ? null
                                : () => setState(() => _icon = null),
                            child: const Text('Clear'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final option in TagVisuals.icons)
                          ChoiceChip(
                            selected: _icon == option.key,
                            avatar: Icon(option.icon, size: 18),
                            label: Text(option.label),
                            onSelected: _saving
                                ? null
                                : (selected) {
                                    setState(
                                      () =>
                                          _icon = selected ? option.key : null,
                                    );
                                  },
                          ),
                      ],
                    ),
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
                  : Text(_isEditing ? 'Save changes' : 'Create tag'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.hex,
    required this.selected,
    required this.onTap,
  });

  final String hex;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = parseHexColor(hex) ?? Theme.of(context).colorScheme.primary;
    return Semantics(
      label: 'Color $hex',
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: selected
                ? Border.all(
                    color: Theme.of(context).colorScheme.onSurface,
                    width: 2.5,
                  )
                : null,
          ),
          child: selected
              ? const Icon(Icons.check, color: Colors.white, size: 18)
              : null,
        ),
      ),
    );
  }
}
