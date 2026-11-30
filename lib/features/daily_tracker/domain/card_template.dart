import 'package:life_tracker/shared/domain/day_card.dart';

/// A reusable template for quickly adding recurring cards to a day
/// (e.g. Breakfast 7:00–7:30).
class CardTemplate {
  const CardTemplate({
    required this.id,
    required this.tagId,
    required this.title,
    this.defaultStart,
    this.defaultEnd,
    this.updatedAt,
  });

  final String id;
  final String tagId;
  final String title;
  final ClockTime? defaultStart;
  final ClockTime? defaultEnd;
  final DateTime? updatedAt;

  CardTemplate copyWith({
    String? tagId,
    String? title,
    ClockTime? Function()? defaultStart,
    ClockTime? Function()? defaultEnd,
  }) {
    return CardTemplate(
      id: id,
      tagId: tagId ?? this.tagId,
      title: title ?? this.title,
      defaultStart: defaultStart != null ? defaultStart() : this.defaultStart,
      defaultEnd: defaultEnd != null ? defaultEnd() : this.defaultEnd,
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CardTemplate &&
      other.id == id &&
      other.tagId == tagId &&
      other.title == title &&
      other.defaultStart == defaultStart &&
      other.defaultEnd == defaultEnd &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, tagId, title, defaultStart, defaultEnd, updatedAt);
}
