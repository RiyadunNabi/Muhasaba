import 'package:material_ui/material_ui.dart';

/// Curated set of Material icons that users can pick for tags.
///
/// Keys match `tags.icon` in the database (including the values used in
/// `supabase/seed.sql`).
class TagIconOption {
  const TagIconOption(this.key, this.label, this.icon);

  final String key;
  final String label;
  final IconData icon;
}

abstract final class TagVisuals {
  static const List<TagIconOption> icons = [
    TagIconOption('mosque', 'Prayer', Icons.mosque_outlined),
    TagIconOption('school', 'Study', Icons.school_outlined),
    TagIconOption('code', 'Coding', Icons.code_rounded),
    TagIconOption('restaurant', 'Eating', Icons.restaurant_outlined),
    TagIconOption('work', 'Work', Icons.work_outline),
    TagIconOption('book', 'Reading', Icons.menu_book_outlined),
    TagIconOption('fitness', 'Fitness', Icons.fitness_center_outlined),
    TagIconOption('bedtime', 'Sleep', Icons.bedtime_outlined),
    TagIconOption('nap', 'Power Nap', Icons.snooze_outlined),
    TagIconOption('break', 'Break', Icons.coffee_outlined),
    TagIconOption('home', 'Home', Icons.home_outlined),
    TagIconOption('people', 'Family', Icons.people_outline),
    TagIconOption('commute', 'Travel', Icons.directions_transit_outlined),
    TagIconOption('wallet', 'Finance', Icons.account_balance_wallet_outlined),
    TagIconOption('health', 'Health', Icons.favorite_outline),
    TagIconOption('star', 'Goal', Icons.star_outline),
    TagIconOption('checklist', 'Task', Icons.checklist_rounded),
    TagIconOption('label', 'Other', Icons.label_outline),
  ];

  /// Curated hex palette (`#RRGGBB`) for tags.
  static const List<String> colorPalette = [
    '#10B981', // Emerald (Prayer)
    '#3B82F6', // Blue (Study)
    '#6366F1', // Indigo (Coding)
    '#8B5CF6', // Violet
    '#EC4899', // Pink
    '#EF4444', // Red
    '#F97316', // Orange
    '#F59E0B', // Amber (Eating)
    '#84CC16', // Lime
    '#14B8A6', // Teal
    '#06B6D4', // Cyan
    '#64748B', // Slate
  ];

  static final Map<String, IconData> _byKey = {
    for (final opt in icons) opt.key: opt.icon,
  };

  /// Looks up the [IconData] for a stored `tags.icon` key, falling back to a
  /// neutral tag icon when unknown or unset.
  static IconData iconFor(String? key) => _byKey[key] ?? Icons.label_outline;
}
