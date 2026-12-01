import 'package:life_tracker/shared/domain/tag.dart';

/// Definition of a starter / frequently used tag and its optional default
/// sub-tags.
class DefaultTagPreset {
  const DefaultTagPreset({
    required this.name,
    required this.color,
    required this.icon,
    this.subTags = const [],
  });

  final String name;
  final String color;
  final String icon;
  final List<DefaultTagPreset> subTags;
}

/// Curated set of everyday default tags for Muhasaba (shared by first-login
/// seeding and the Tags tab quick-add section).
abstract final class DefaultTagsCatalog {
  static const List<DefaultTagPreset> presets = [
    DefaultTagPreset(
      name: 'Study',
      color: '#3B82F6',
      icon: 'school',
      subTags: [
        DefaultTagPreset(name: 'Coding', color: '#6366F1', icon: 'code'),
        DefaultTagPreset(name: 'Reading', color: '#06B6D4', icon: 'book'),
        DefaultTagPreset(name: 'Classes', color: '#3B82F6', icon: 'school'),
      ],
    ),
    DefaultTagPreset(name: 'Sleeping', color: '#6366F1', icon: 'bedtime'),
    DefaultTagPreset(name: 'Power Nap', color: '#8B5CF6', icon: 'nap'),
    DefaultTagPreset(
      name: 'Eating',
      color: '#F59E0B',
      icon: 'restaurant',
      subTags: [
        DefaultTagPreset(
          name: 'Breakfast',
          color: '#F59E0B',
          icon: 'restaurant',
        ),
        DefaultTagPreset(name: 'Lunch', color: '#F59E0B', icon: 'restaurant'),
        DefaultTagPreset(name: 'Dinner', color: '#F59E0B', icon: 'restaurant'),
      ],
    ),
    DefaultTagPreset(
      name: 'Prayer',
      color: '#10B981',
      icon: 'mosque',
      subTags: [
        DefaultTagPreset(name: 'Fajr', color: '#10B981', icon: 'mosque'),
        DefaultTagPreset(name: 'Dhuhr', color: '#10B981', icon: 'mosque'),
        DefaultTagPreset(name: 'Asr', color: '#10B981', icon: 'mosque'),
        DefaultTagPreset(name: 'Maghrib', color: '#10B981', icon: 'mosque'),
        DefaultTagPreset(name: 'Isha', color: '#10B981', icon: 'mosque'),
      ],
    ),
    DefaultTagPreset(name: 'Exercise', color: '#F97316', icon: 'fitness'),
    DefaultTagPreset(name: 'Work', color: '#14B8A6', icon: 'work'),
    DefaultTagPreset(name: 'Quran', color: '#10B981', icon: 'book'),
    DefaultTagPreset(name: 'Family', color: '#EC4899', icon: 'people'),
    DefaultTagPreset(name: 'Break', color: '#06B6D4', icon: 'break'),
    DefaultTagPreset(name: 'Commute', color: '#64748B', icon: 'commute'),
    DefaultTagPreset(name: 'Personal Care', color: '#84CC16', icon: 'health'),
  ];

  /// Returns all top-level presets whose name does not already exist among
  /// [existing] top-level tags (case-insensitive, including archived tags so
  /// archived defaults are not re-suggested as duplicates).
  static List<DefaultTagPreset> missingFrom(Iterable<Tag> existing) {
    final existingRootNames = {
      for (final tag in existing)
        if (tag.parentId == null) tag.name.trim().toLowerCase(),
    };
    return [
      for (final preset in presets)
        if (!existingRootNames.contains(preset.name.toLowerCase())) preset,
    ];
  }
}
