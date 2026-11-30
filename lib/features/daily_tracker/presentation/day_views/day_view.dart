import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:material_ui/material_ui.dart';

/// Pluggable day visualization interface (spec §4.1 & §11.3).
///
/// v1 implements a chronological list/timeline (`'list'`). Future views
/// (e.g. `'spiral_clock'`, `'circular_clock'`, `'kanban'`) implement this
/// interface without touching card data or backend logic.
abstract interface class DayView {
  /// Stable identifier persisted in `profiles.preferred_day_view`.
  String get id;

  /// Label shown in the view switcher.
  String get displayName;

  IconData get icon;

  /// Renders [cards] for [date] using [tagTree] for tag names, ancestor paths,
  /// inherited colors and icons.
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
  });
}
