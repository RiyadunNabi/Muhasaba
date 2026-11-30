import 'package:life_tracker/features/daily_tracker/domain/daily_card_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// Maps between `muhasaba.cards` JSON rows and domain [DayCard] objects.
abstract final class DayCardDto {
  static DayCard fromMap(Map<String, dynamic> map) {
    final rawDate = map['card_date'] as String;
    final parsedDate = DateTime.parse(rawDate);
    return DayCard(
      id: map['id'] as String,
      tagId: map['tag_id'] as String,
      templateId: map['template_id'] as String?,
      cardDate: DateTime(parsedDate.year, parsedDate.month, parsedDate.day),
      title: map['title'] as String,
      startTime: ClockTime.tryParseSql(map['start_time'] as String?),
      endTime: ClockTime.tryParseSql(map['end_time'] as String?),
      status: CardStatus.fromWire((map['status'] as String?) ?? 'pending'),
      note: map['note'] as String?,
      completedAt: map['completed_at'] != null
          ? DateTime.parse(map['completed_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }

  static Map<String, dynamic> toInsertMap(CardDraft draft) => {
    'tag_id': draft.tagId,
    'template_id': draft.templateId,
    'card_date': formatSqlDate(draft.cardDate),
    'title': draft.title,
    'start_time': draft.startTime?.toSqlString(),
    'end_time': draft.endTime?.toSqlString(),
    'status': draft.status.name,
    'note': draft.note,
  };

  static Map<String, dynamic> toUpdateMap(DayCard card) => {
    'tag_id': card.tagId,
    'template_id': card.templateId,
    'card_date': formatSqlDate(card.cardDate),
    'title': card.title,
    'start_time': card.startTime?.toSqlString(),
    'end_time': card.endTime?.toSqlString(),
    'status': card.status.name,
    'note': card.note,
  };
}
