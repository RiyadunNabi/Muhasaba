import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/list_view/list_day_view.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final day = DateTime(2026, 11, 30);

  group('buildTimelineEntries & gapHeightForMinutes', () {
    test('inserts proportional gaps between timed cards', () {
      final cards = [
        DayCard(
          id: '1',
          tagId: 'study',
          cardDate: day,
          title: 'Study',
          startTime: const ClockTime(hour: 14, minute: 0),
          endTime: const ClockTime(hour: 16, minute: 0),
        ),
        DayCard(
          id: '2',
          tagId: 'asr',
          cardDate: day,
          title: 'Asr',
          startTime: const ClockTime(hour: 16, minute: 15),
          endTime: const ClockTime(hour: 16, minute: 30),
        ),
        DayCard(
          id: '3',
          tagId: 'run',
          cardDate: day,
          title: 'Running',
          startTime: const ClockTime(hour: 17, minute: 0),
          endTime: const ClockTime(hour: 18, minute: 0),
        ),
      ];

      final entries = buildTimelineEntries(cards);
      expect(entries.length, 5);

      final gap1 = entries[1] as TimelineGapEntry;
      final gap2 = entries[3] as TimelineGapEntry;
      expect(gap1.durationMinutes, 15);
      expect(gap1.start, const ClockTime(hour: 16, minute: 0));
      expect(gap1.end, const ClockTime(hour: 16, minute: 15));

      expect(gap2.durationMinutes, 30);
      expect(gap2.start, const ClockTime(hour: 16, minute: 30));
      expect(gap2.end, const ClockTime(hour: 17, minute: 0));

      // Larger time gap must render visibly taller.
      expect(
        gapHeightForMinutes(gap2.durationMinutes),
        greaterThan(gapHeightForMinutes(gap1.durationMinutes)),
      );
      expect(gapHeightForMinutes(120), greaterThan(gapHeightForMinutes(60)));
      expect(gapHeightForMinutes(600), 220.0); // capped cleanly
    });

    test('skips gaps for back-to-back and overlapping cards', () {
      final cards = [
        DayCard(
          id: '1',
          tagId: 't',
          cardDate: day,
          title: 'Long block',
          startTime: const ClockTime(hour: 14, minute: 0),
          endTime: const ClockTime(hour: 17, minute: 0),
        ),
        DayCard(
          id: '2',
          tagId: 't',
          cardDate: day,
          title: 'Nested card',
          startTime: const ClockTime(hour: 15, minute: 0),
          endTime: const ClockTime(hour: 15, minute: 30),
        ),
        DayCard(
          id: '3',
          tagId: 't',
          cardDate: day,
          title: 'Back-to-back',
          startTime: const ClockTime(hour: 17, minute: 0),
          endTime: const ClockTime(hour: 17, minute: 30),
        ),
        DayCard(id: '4', tagId: 't', cardDate: day, title: 'Untimed task'),
      ];

      final entries = buildTimelineEntries(cards);
      expect(entries.whereType<TimelineGapEntry>(), isEmpty);
      expect(entries.whereType<TimelineSectionLabel>().single.label, 'Anytime');
    });
  });

  testWidgets('renders shaded gaps with larger height for larger time gaps', (
    tester,
  ) async {
    ClockTime? tappedStart;
    ClockTime? tappedEnd;

    final cards = [
      DayCard(
        id: '1',
        tagId: 'study',
        cardDate: day,
        title: 'Study',
        startTime: const ClockTime(hour: 14, minute: 0),
        endTime: const ClockTime(hour: 16, minute: 0),
      ),
      DayCard(
        id: '2',
        tagId: 'prayer',
        cardDate: day,
        title: 'Asr',
        startTime: const ClockTime(hour: 16, minute: 15),
        endTime: const ClockTime(hour: 16, minute: 30),
      ),
      DayCard(
        id: '3',
        tagId: 'run',
        cardDate: day,
        title: 'Running',
        startTime: const ClockTime(hour: 17, minute: 0),
        endTime: const ClockTime(hour: 18, minute: 0),
      ),
    ];

    final tags = TagTree(const [
      Tag(id: 'study', name: 'Study', color: '#3B82F6'),
      Tag(id: 'prayer', name: 'Asr', color: '#10B981'),
      Tag(id: 'run', name: 'Fitness', color: '#F97316'),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => const ListDayView().buildView(
              context,
              date: day,
              cards: cards,
              tagTree: tags,
              onSetStatus: (_, _) {},
              onEditCard: (_) {},
              onDuplicateCard: (_) {},
              onSaveAsTemplate: (_) {},
              onDeleteCard: (_) {},
              onTapGap: (start, end) {
                tappedStart = start;
                tappedEnd = end;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('15m gap • 4:00 PM – 4:15 PM'), findsOneWidget);
    expect(find.text('30m gap • 4:30 PM – 5:00 PM'), findsOneWidget);

    // Tap the 30m gap to trigger quick-scheduling in that exact slot.
    await tester.tap(find.text('30m gap • 4:30 PM – 5:00 PM'));
    await tester.pumpAndSettle();
    expect(tappedStart, const ClockTime(hour: 16, minute: 30));
    expect(tappedEnd, const ClockTime(hour: 17, minute: 0));
  });

  test('parseCardNote separates Waqt window from extra note lines', () {
    final onlyWaqt = parseCardNote('Waqt: 11:48 AM – 3:35 PM');
    expect(onlyWaqt.waqtWindow, '11:48 AM – 3:35 PM');
    expect(onlyWaqt.extraNote, isNull);

    final both = parseCardNote('Waqt: 11:48 AM – 3:35 PM\nPrayed in jamaah');
    expect(both.waqtWindow, '11:48 AM – 3:35 PM');
    expect(both.extraNote, 'Prayed in jamaah');

    final regular = parseCardNote('Read Surah Kahf');
    expect(regular.waqtWindow, isNull);
    expect(regular.extraNote, 'Read Surah Kahf');
  });

  testWidgets('renders prayer performing time alongside Waqt window badge', (
    tester,
  ) async {
    final cards = [
      DayCard(
        id: 'p-dhuhr',
        tagId: 'dhuhr',
        cardDate: day,
        title: 'Dhuhr',
        startTime: const ClockTime(hour: 13, minute: 15),
        endTime: const ClockTime(hour: 13, minute: 35),
        note: 'Waqt: 11:48 AM – 3:35 PM\nPrayed in jamaah',
      ),
    ];

    final tags = TagTree(const [
      Tag(id: 'prayer', name: 'Prayer', color: '#10B981'),
      Tag(id: 'dhuhr', name: 'Dhuhr', parentId: 'prayer'),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => const ListDayView().buildView(
              context,
              date: day,
              cards: cards,
              tagTree: tags,
              onSetStatus: (_, _) {},
              onEditCard: (_) {},
              onDuplicateCard: (_) {},
              onSaveAsTemplate: (_) {},
              onDeleteCard: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dhuhr'), findsOneWidget);
    expect(find.text('1:15 PM – 1:35 PM (20m)'), findsOneWidget);
    expect(find.text('Waqt: 11:48 AM – 3:35 PM'), findsOneWidget);
    expect(find.text('Prayed in jamaah'), findsOneWidget);
  });

  testWidgets('supports overnight cards and swipe right/left status gestures', (
    tester,
  ) async {
    final statusChanges = <(String, CardStatus)>[];
    final cards = [
      DayCard(
        id: 'sleep-1',
        tagId: 'sleep',
        cardDate: day,
        title: 'Sleeping',
        startTime: const ClockTime(hour: 23, minute: 30),
        endTime: const ClockTime(hour: 5, minute: 0),
      ),
    ];
    final tags = TagTree(const [
      Tag(id: 'sleep', name: 'Sleeping', color: '#6366F1', icon: 'bedtime'),
    ]);

    expect(buildTimelineEntries(cards).whereType<TimelineGapEntry>(), isEmpty);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => const ListDayView().buildView(
              context,
              date: day,
              cards: cards,
              tagTree: tags,
              onSetStatus: (card, status) =>
                  statusChanges.add((card.id, status)),
              onEditCard: (_) {},
              onDuplicateCard: (_) {},
              onSaveAsTemplate: (_) {},
              onDeleteCard: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('11:30 PM – 5:00 AM (+1d) (5h 30m)'), findsOneWidget);

    // Swipe right -> marks Done.
    await tester.drag(find.byType(Dismissible), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(statusChanges.last, ('sleep-1', CardStatus.done));

    // Swipe left -> marks Skipped.
    await tester.drag(find.byType(Dismissible), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(statusChanges.last, ('sleep-1', CardStatus.skipped));
  });
}
