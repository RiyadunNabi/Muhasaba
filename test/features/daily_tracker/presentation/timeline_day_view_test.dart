import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/timeline_view/timeline_day_view.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final day = DateTime(2026, 12, 4);

  group('TimelineDayView layout helpers', () {
    test('formatTimelineHour formats zero-padded 12-hour clock labels', () {
      expect(formatTimelineHour(0), '12:00 AM');
      expect(formatTimelineHour(5), '05:00 AM');
      expect(formatTimelineHour(6), '06:00 AM');
      expect(formatTimelineHour(12), '12:00 PM');
      expect(formatTimelineHour(18), '06:00 PM');
      expect(formatTimelineHour(23), '11:00 PM');
    });

    test(
      'initialTimelineScrollHour defaults to 5 AM and tracks earliest card',
      () {
        expect(initialTimelineScrollHour(const []), 5.0);
        final cards = [
          DayCard(
            id: '1',
            tagId: 'study',
            cardDate: day,
            title: 'Study',
            startTime: const ClockTime(hour: 9, minute: 0),
            endTime: const ClockTime(hour: 11, minute: 0),
          ),
          DayCard(
            id: '2',
            tagId: 'fajr',
            cardDate: day,
            title: 'Fajr',
            startTime: const ClockTime(hour: 5, minute: 30),
            endTime: const ClockTime(hour: 5, minute: 50),
          ),
        ];
        expect(initialTimelineScrollHour(cards), closeTo(5.0, 0.001));
      },
    );

    test('layoutTimelineCards packs overlapping cards into side-by-side columns and enforces prayer min height', () {
      final cards = [
        DayCard(
          id: 'fajr',
          tagId: 'prayer',
          cardDate: day,
          title: 'Fajr',
          startTime: const ClockTime(hour: 5, minute: 15),
          endTime: const ClockTime(hour: 5, minute: 30),
          note: 'Waqt: 5:00 AM – 6:15 AM',
        ),
        DayCard(
          id: 'a',
          tagId: 'study',
          cardDate: day,
          title: 'Lecture',
          startTime: const ClockTime(hour: 9, minute: 0),
          endTime: const ClockTime(hour: 11, minute: 0),
        ),
        DayCard(
          id: 'b',
          tagId: 'work',
          cardDate: day,
          title: 'Quick Call',
          startTime: const ClockTime(hour: 9, minute: 30),
          endTime: const ClockTime(hour: 10, minute: 30),
        ),
        DayCard(
          id: 'sleep',
          tagId: 'sleep',
          cardDate: day,
          title: 'Sleeping',
          startTime: const ClockTime(hour: 23, minute: 30),
          endTime: const ClockTime(hour: 5, minute: 0),
        ),
      ];

      final placements = layoutTimelineCards(cards);
      expect(placements.length, 4);
      expect(kTimelineHourHeight, lessThanOrEqualTo(52.0));

      final fajr = placements.firstWhere((p) => p.card.id == 'fajr');
      expect(fajr.top, closeTo(5.25 * kTimelineHourHeight, 0.01));
      expect(fajr.height, greaterThanOrEqualTo(48.0));
      expect(fajr.columnCount, 1);

      final lecture = placements.firstWhere((p) => p.card.id == 'a');
      final call = placements.firstWhere((p) => p.card.id == 'b');
      expect(lecture.columnCount, 2);
      expect(call.columnCount, 2);
      expect(lecture.column, isNot(call.column));

      final sleep = placements.firstWhere((p) => p.card.id == 'sleep');
      expect(sleep.top, closeTo(23.5 * kTimelineHourHeight, 0.01));
      expect(sleep.height, greaterThanOrEqualTo(36.0));
    });
  });

  testWidgets(
    'TimelineDayView renders hourly rows, prayer Waqt card, Anytime tray, tap-to-schedule, and swipe gestures',
    (tester) async {
      final statusChanges = <(String, CardStatus)>[];
      ClockTime? tappedStart;
      ClockTime? tappedEnd;

      final cards = [
        DayCard(
          id: 'fajr',
          tagId: 'prayer',
          cardDate: day,
          title: 'Fajr',
          startTime: const ClockTime(hour: 5, minute: 15),
          endTime: const ClockTime(hour: 5, minute: 35),
          note: 'Waqt: 5:02 AM – 6:18 AM',
        ),
        DayCard(
          id: 'study',
          tagId: 'study',
          cardDate: day,
          title: 'Morning Study',
          startTime: const ClockTime(hour: 6, minute: 15),
          endTime: const ClockTime(hour: 7, minute: 45),
        ),
        DayCard(
          id: 'untimed',
          tagId: 'study',
          cardDate: day,
          title: 'Read Surah Kahf',
        ),
      ];

      final tags = TagTree(const [
        Tag(id: 'prayer', name: 'Prayer', color: '#10B981', icon: 'mosque'),
        Tag(id: 'study', name: 'Study', color: '#3B82F6', icon: 'school'),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => const TimelineDayView().buildView(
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

      // Hourly gutter labels and cards render cleanly.
      expect(find.text('05:00 AM'), findsOneWidget);
      expect(find.text('06:00 AM'), findsOneWidget);
      expect(find.text('08:00 AM'), findsOneWidget);
      expect(find.text('Fajr'), findsOneWidget);
      expect(find.text('Waqt: 5:02 AM – 6:18 AM'), findsOneWidget);
      expect(find.text('Morning Study'), findsOneWidget);

      // Untimed card appears in the Anytime tray at top.
      expect(find.text('Anytime (1)'), findsOneWidget);
      expect(find.text('Read Surah Kahf'), findsOneWidget);

      // Tapping an empty hour row (08:00 AM) schedules an 8:00-9:00 AM slot.
      await tester.tap(find.byKey(const ValueKey('timeline_hour_8')));
      await tester.pumpAndSettle();
      expect(tappedStart, const ClockTime(hour: 8, minute: 0));
      expect(tappedEnd, const ClockTime(hour: 9, minute: 0));

      // Swipe right on Fajr card marks Done; swipe left marks Skipped.
      final fajrSwipe = find.byKey(const ValueKey('timeline_swipe_fajr'));
      await tester.drag(fajrSwipe, const Offset(400, 0));
      await tester.pumpAndSettle();
      expect(statusChanges.last, ('fajr', CardStatus.done));

      await tester.drag(fajrSwipe, const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(statusChanges.last, ('fajr', CardStatus.skipped));
    },
  );
}
