import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// Maps between `muhasaba.card_templates` JSON rows and [CardTemplate].
abstract final class CardTemplateDto {
  static CardTemplate fromMap(Map<String, dynamic> map) {
    return CardTemplate(
      id: map['id'] as String,
      tagId: map['tag_id'] as String,
      title: map['title'] as String,
      defaultStart: ClockTime.tryParseSql(map['default_start'] as String?),
      defaultEnd: ClockTime.tryParseSql(map['default_end'] as String?),
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }

  static Map<String, dynamic> toInsertMap(CardTemplateDraft draft) => {
    'tag_id': draft.tagId,
    'title': draft.title,
    'default_start': draft.defaultStart?.toSqlString(),
    'default_end': draft.defaultEnd?.toSqlString(),
  };

  static Map<String, dynamic> toUpdateMap(CardTemplate template) => {
    'tag_id': template.tagId,
    'title': template.title,
    'default_start': template.defaultStart?.toSqlString(),
    'default_end': template.defaultEnd?.toSqlString(),
  };
}
