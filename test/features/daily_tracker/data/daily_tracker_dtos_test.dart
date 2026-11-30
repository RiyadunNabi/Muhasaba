import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/features/daily_tracker/data/card_template_dto.dart';
import 'package:life_tracker/features/daily_tracker/data/day_card_dto.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_card_repository.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

void main() {
  test('ClockTime parses SQL times and formats 12h/24h strings', () {
    final t = ClockTime.tryParseSql('07:30:00');
    expect(t, const ClockTime(hour: 7, minute: 30));
    expect(t?.toSqlString(), '07:30:00');
    expect(t?.to12HourString(), '7:30 AM');
    expect(const ClockTime(hour: 13, minute: 5).to12HourString(), '1:05 PM');
    expect(const ClockTime(hour: 0, minute: 0).to12HourString(), '12:00 AM');
    expect(ClockTime.tryParseSql('invalid'), isNull);
  });

  test('DayCardDto round-trips map fields', () {
    final card = DayCardDto.fromMap({
      'id': 'c-1',
      'tag_id': 't-1',
      'template_id': 'tpl-1',
      'card_date': '2026-11-30',
      'title': 'Breakfast',
      'start_time': '07:00:00',
      'end_time': '07:30:00',
      'status': 'done',
      'note': 'Oats',
      'completed_at': '2026-11-30T07:35:00Z',
      'updated_at': '2026-11-30T07:35:00Z',
    });

    expect(card.id, 'c-1');
    expect(card.cardDate, DateTime(2026, 11, 30));
    expect(card.startTime, const ClockTime(hour: 7, minute: 0));
    expect(card.endTime, const ClockTime(hour: 7, minute: 30));
    expect(card.status, CardStatus.done);
    expect(card.durationMinutes, 30);

    expect(
      DayCardDto.toInsertMap(
        CardDraft(
          tagId: 't-1',
          templateId: 'tpl-1',
          cardDate: DateTime(2026, 11, 30),
          title: 'Breakfast',
          startTime: const ClockTime(hour: 7, minute: 0),
          endTime: const ClockTime(hour: 7, minute: 30),
          note: 'Oats',
        ),
      ),
      {
        'tag_id': 't-1',
        'template_id': 'tpl-1',
        'card_date': '2026-11-30',
        'title': 'Breakfast',
        'start_time': '07:00:00',
        'end_time': '07:30:00',
        'status': 'pending',
        'note': 'Oats',
      },
    );
  });

  test('CardTemplateDto parses and serializes', () {
    final tpl = CardTemplateDto.fromMap({
      'id': 'tpl-1',
      'tag_id': 'eating',
      'title': 'Breakfast',
      'default_start': '07:00:00',
      'default_end': '07:30:00',
    });
    expect(tpl.title, 'Breakfast');
    expect(tpl.defaultStart, const ClockTime(hour: 7, minute: 0));

    expect(
      CardTemplateDto.toInsertMap(
        const CardTemplateDraft(
          tagId: 'eating',
          title: 'Breakfast',
          defaultStart: ClockTime(hour: 7, minute: 0),
          defaultEnd: ClockTime(hour: 7, minute: 30),
        ),
      ),
      {
        'tag_id': 'eating',
        'title': 'Breakfast',
        'default_start': '07:00:00',
        'default_end': '07:30:00',
      },
    );
  });
}
