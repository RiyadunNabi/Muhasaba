import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_day_view.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_geometry.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final day = DateTime(2026, 12, 4);

  group('Clock24hGeometry', () {
    final geo = Clock24hGeometry.forRadius(150);

    test('places daytime (7AM-5PM) on outer ring and nighttime (7PM-5AM) on inner ring', () {
      expect(geo.radiusForHour(12.0), closeTo(geo.outerRadius, 0.001));
      expect(geo.radiusForHour(9.0), closeTo(geo.outerRadius, 0.001));
      expect(geo.radiusForHour(15.0), closeTo(geo.outerRadius, 0.001));

      expect(geo.radiusForHour(0.0), closeTo(geo.innerRadius, 0.001));
      expect(geo.radiusForHour(3.0), closeTo(geo.innerRadius, 0.001));
      expect(geo.radiusForHour(21.0), closeTo(geo.innerRadius, 0.001));
    });

    test(
      'crosses symmetrically through the exact midpoint at 6 AM and 6 PM',
      () {
        final mid = (geo.outerRadius + geo.innerRadius) / 2.0;
        expect(geo.radiusForHour(6.0), closeTo(mid, 0.001));
        expect(geo.radiusForHour(18.0), closeTo(mid, 0.001));

        // 5 AM -> 7 AM increases outward; 5 PM -> 7 PM decreases inward.
        expect(geo.radiusForHour(6.5), greaterThan(mid));
        expect(geo.radiusForHour(18.5), lessThan(mid));
      },
    );

    test('hitTestHour distinguishes outer Day ring from inner Night ring', () {
      // 3 o'clock = angle 0.
      final day3pm = geo.hitTestHour(
        distanceFromCenter: geo.outerRadius,
        angleRadians: 0.0,
      );
      expect(day3pm, closeTo(15.0, 0.05));

      final night3am = geo.hitTestHour(
        distanceFromCenter: geo.innerRadius,
        angleRadians: 0.0,
      );
      expect(night3am, closeTo(3.0, 0.05));

      // Center open hole returns null.
      expect(
        geo.hitTestHour(distanceFromCenter: 5.0, angleRadians: 0.0),
        isNull,
      );

      // Right at 6 o'clock (angle = π/2) prefers evening over-pass (18.0).
      final cross = geo.hitTestHour(
        distanceFromCenter: (geo.outerRadius + geo.innerRadius) / 2.0,
        angleRadians: math.pi / 2.0,
      );
      expect(cross, closeTo(18.0, 0.05));
    });

    test(
      'clockSpansForCard splits overnight cards seamlessly across midnight',
      () {
        final sleep = DayCard(
          id: 'sleep',
          tagId: 'sleeping',
          cardDate: day,
          title: 'Sleeping',
          startTime: const ClockTime(hour: 23, minute: 30),
          endTime: const ClockTime(hour: 5, minute: 0),
        );
        final spans = clockSpansForCard(sleep);
        expect(spans.length, 2);
        expect(spans[0].startHour, closeTo(23.5, 0.001));
        expect(spans[0].endHour, 24.0);
        expect(spans[1].startHour, 0.0);
        expect(spans[1].endHour, 5.0);
      },
    );

    test('splitForOverpass isolates 5:12 PM - 6:48 PM into the over-layer', () {
      final pieces = splitForOverpass(16.0, 20.0);
      expect(pieces.length, 3);
      expect(pieces[0].overpass, isFalse);
      expect(pieces[1].overpass, isTrue);
      expect(pieces[1].start, closeTo(17.2, 0.001));
      expect(pieces[1].end, closeTo(18.8, 0.001));
      expect(pieces[2].overpass, isFalse);
    });
  });

  testWidgets(
    'Clock24hDayView renders dial, legend, and selects cards on tap',
    (tester) async {
      final cards = [
        DayCard(
          id: 'c1',
          tagId: 'study',
          cardDate: day,
          title: 'Deep Study',
          startTime: const ClockTime(hour: 9, minute: 0),
          endTime: const ClockTime(hour: 12, minute: 0),
        ),
        DayCard(
          id: 'c2',
          tagId: 'sleep',
          cardDate: day,
          title: 'Night Sleep',
          startTime: const ClockTime(hour: 23, minute: 0),
          endTime: const ClockTime(hour: 5, minute: 0),
        ),
        DayCard(id: 'c3', tagId: 'study', cardDate: day, title: 'Read notes'),
      ];
      final tags = TagTree(const [
        Tag(id: 'study', name: 'Study', color: '#3B82F6', icon: 'school'),
        Tag(id: 'sleep', name: 'Sleeping', color: '#6366F1', icon: 'bedtime'),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => const Clock24hDayView().buildView(
                context,
                date: day,
                cards: cards,
                tagTree: tags,
                onSetStatus: (_, _) {},
                onEditCard: (_) {},
                onDuplicateCard: (_) {},
                onSaveAsTemplate: (_) {},
                onDeleteCard: (_) {},
                onTapGap: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Outer: Day (6 AM – 6 PM)'), findsOneWidget);
      expect(find.text('Inner: Night (6 PM – 6 AM)'), findsOneWidget);
      expect(find.text('9h'), findsOneWidget); // 3h study + 6h overnight sleep
      expect(find.text('Deep Study'), findsOneWidget);
      expect(find.text('Night Sleep'), findsOneWidget);
      expect(find.text('Read notes'), findsOneWidget);
      expect(find.text('Anytime'), findsWidgets);

      // Tap legend item to select and highlight Deep Study in center & banner.
      await tester.tap(find.text('Deep Study'));
      await tester.pumpAndSettle();

      // Title now appears in center readout, selected banner, and legend tile.
      expect(find.text('Deep Study'), findsNWidgets(3));
      expect(find.byTooltip('Close selection'), findsOneWidget);
    },
  );
}
