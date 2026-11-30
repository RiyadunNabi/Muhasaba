import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// Data needed to create a new [CardTemplate].
class CardTemplateDraft {
  const CardTemplateDraft({
    required this.tagId,
    required this.title,
    this.defaultStart,
    this.defaultEnd,
  });

  final String tagId;
  final String title;
  final ClockTime? defaultStart;
  final ClockTime? defaultEnd;
}

/// Contract for reusable card templates (`muhasaba.card_templates`).
abstract interface class CardTemplateRepository {
  Future<List<CardTemplate>> fetchTemplates();

  Future<CardTemplate> createTemplate(CardTemplateDraft draft);

  Future<CardTemplate> updateTemplate(CardTemplate template);

  Future<void> deleteTemplate(String id);
}
