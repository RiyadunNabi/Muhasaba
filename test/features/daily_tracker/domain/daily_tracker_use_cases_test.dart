import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_card_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

import '../../../helpers/fake_daily_tracker_repositories.dart';

void main() {
  final today = DateTime(2026, 11, 30);
  final yesterday = DateTime(2026, 11, 29);

  group('sortCardsChronologically', () {
    test(
      'orders timed cards by start then end, untimed cards last by title',
      () {
        final cards = [
          DayCard(id: 'u2', tagId: 't', cardDate: today, title: 'Zebra'),
          DayCard(
            id: 'c2',
            tagId: 't',
            cardDate: today,
            title: 'Lunch',
            startTime: const ClockTime(hour: 13, minute: 0),
            endTime: const ClockTime(hour: 13, minute: 30),
          ),
          DayCard(id: 'u1', tagId: 't', cardDate: today, title: 'Alpha'),
          DayCard(
            id: 'c1',
            tagId: 't',
            cardDate: today,
            title: 'Breakfast',
            startTime: const ClockTime(hour: 7, minute: 0),
            endTime: const ClockTime(hour: 7, minute: 30),
          ),
        ];

        expect(sortCardsChronologically(cards).map((c) => c.id), [
          'c1',
          'c2',
          'u1',
          'u2',
        ]);
      },
    );
  });

  group('CreateCard & UpdateCard', () {
    late FakeDailyCardRepository repo;

    setUp(() => repo = FakeDailyCardRepository());

    test('normalizes title, date, and blank note', () async {
      final created = await CreateCard(repo)(
        CardDraft(
          tagId: 'study',
          cardDate: DateTime(2026, 11, 30, 18, 45),
          title: '  Algorithms   Practice ',
          startTime: const ClockTime(hour: 9, minute: 0),
          endTime: const ClockTime(hour: 10, minute: 30),
          note: '   ',
        ),
      );
      expect(created.title, 'Algorithms Practice');
      expect(created.cardDate, DateTime(2026, 11, 30));
      expect(created.note, isNull);
      expect(created.durationMinutes, 90);
    });

    test(
      'rejects empty title and missing tag, and supports overnight cards',
      () async {
        final create = CreateCard(repo);
        expect(
          () => create(CardDraft(tagId: 't', cardDate: today, title: '  ')),
          throwsA(isA<ValidationFailure>()),
        );
        expect(
          () => create(CardDraft(tagId: '', cardDate: today, title: 'Read')),
          throwsA(isA<ValidationFailure>()),
        );

        final sleep = await create(
          CardDraft(
            tagId: 'sleep',
            cardDate: today,
            title: 'Sleeping',
            startTime: const ClockTime(hour: 23, minute: 30),
            endTime: const ClockTime(hour: 5, minute: 0),
          ),
        );
        expect(sleep.isOvernight, isTrue);
        expect(sleep.durationMinutes, 330); // 5h 30m across midnight
      },
    );
  });

  group('DuplicateCard & CopyPreviousDayPlan & AddCardsFromTemplates', () {
    test(
      'DuplicateCard creates a fresh pending copy on the same date',
      () async {
        final original = DayCard(
          id: 'c1',
          tagId: 'prayer',
          cardDate: today,
          title: 'Fajr',
          startTime: const ClockTime(hour: 5, minute: 0),
          endTime: const ClockTime(hour: 5, minute: 20),
          status: CardStatus.done,
        );
        final repo = FakeDailyCardRepository([original]);

        final copy = await DuplicateCard(repo)(original);
        expect(copy.id, isNot(original.id));
        expect(copy.status, CardStatus.pending);
        expect(copy.title, 'Fajr');
        expect(copy.cardDate, today);
      },
    );

    test(
      'CopyPreviousDayPlan copies yesterday cards as pending onto target',
      () async {
        final repo = FakeDailyCardRepository([
          DayCard(
            id: 'y1',
            tagId: 'eating',
            cardDate: yesterday,
            title: 'Breakfast',
            startTime: const ClockTime(hour: 7, minute: 0),
            status: CardStatus.done,
          ),
          DayCard(
            id: 'y2',
            tagId: 'study',
            cardDate: yesterday,
            title: 'Study',
            startTime: const ClockTime(hour: 9, minute: 0),
            status: CardStatus.skipped,
          ),
        ]);

        final copied = await CopyPreviousDayPlan(repo)(today);
        expect(copied.length, 2);
        expect(copied.every((c) => c.cardDate == today), isTrue);
        expect(copied.every((c) => c.status == CardStatus.pending), isTrue);
        expect(copied.map((c) => c.title), ['Breakfast', 'Study']);
      },
    );

    test('AddCardsFromTemplates creates cards linked to templateId', () async {
      final repo = FakeDailyCardRepository();
      const tpl = CardTemplate(
        id: 'tpl-1',
        tagId: 'eating',
        title: 'Breakfast',
        defaultStart: ClockTime(hour: 7, minute: 0),
        defaultEnd: ClockTime(hour: 7, minute: 30),
      );

      final created = await AddCardsFromTemplates(repo)([
        tpl,
      ], targetDate: today);
      expect(created.single.templateId, 'tpl-1');
      expect(created.single.startTime, const ClockTime(hour: 7, minute: 0));
      expect(created.single.endTime, const ClockTime(hour: 7, minute: 30));
    });
  });

  group('CreateCardTemplate', () {
    test('validates template title and supports overnight templates', () async {
      final repo = FakeCardTemplateRepository();
      final created = await CreateCardTemplate(repo)(
        const CardTemplateDraft(
          tagId: 'eating',
          title: '  Breakfast ',
          defaultStart: ClockTime(hour: 7, minute: 0),
          defaultEnd: ClockTime(hour: 7, minute: 30),
        ),
      );
      expect(created.title, 'Breakfast');

      final sleepTpl = await CreateCardTemplate(repo)(
        const CardTemplateDraft(
          tagId: 'sleep',
          title: 'Night Sleep',
          defaultStart: ClockTime(hour: 22, minute: 30),
          defaultEnd: ClockTime(hour: 5, minute: 0),
        ),
      );
      expect(sleepTpl.title, 'Night Sleep');

      expect(
        () => CreateCardTemplate(repo)(
          const CardTemplateDraft(tagId: 'eating', title: '   '),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });
}
