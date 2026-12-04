import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_day_view.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_geometry.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_painter.dart';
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

    test('continuousRangeForCard unwraps overnight spans for single centered titles', () {
      final study = DayCard(
        id: 'study',
        tagId: 'study',
        cardDate: day,
        title: 'Study',
        startTime: const ClockTime(hour: 9, minute: 0),
        endTime: const ClockTime(hour: 12, minute: 0),
      );
      final studyRange = continuousRangeForCard(study)!;
      expect(studyRange.startHour, closeTo(9.0, 0.001));
      expect(studyRange.endHour, closeTo(12.0, 0.001));

      final sleep = DayCard(
        id: 'sleep',
        tagId: 'sleeping',
        cardDate: day,
        title: 'Sleeping',
        startTime: const ClockTime(hour: 23, minute: 30),
        endTime: const ClockTime(hour: 5, minute: 0),
      );
      final sleepRange = continuousRangeForCard(sleep)!;
      expect(sleepRange.startHour, closeTo(23.5, 0.001));
      expect(sleepRange.endHour, closeTo(29.0, 0.001));
    });

    test('chooseClockTitleMode rotates short prayer cards radially instead of hiding them', () {
      // 15-minute Fajr slice on inner ring (~14px arc, 38px band).
      expect(
        chooseClockTitleMode(
          normalTitleWidth: 24,
          compactTitleWidth: 18,
          totalArcPx: 14,
          bandWidth: 38,
        ),
        ClockTitleMode.radial,
      );

      // 20-minute Maghrib slice (~24px arc, 38px band).
      expect(
        chooseClockTitleMode(
          normalTitleWidth: 46,
          compactTitleWidth: 36,
          totalArcPx: 24,
          bandWidth: 38,
        ),
        ClockTitleMode.radial,
      );

      // Medium 45-minute card where compact tangential fits cleanly.
      expect(
        chooseClockTitleMode(
          normalTitleWidth: 46,
          compactTitleWidth: 34,
          totalArcPx: 44,
          bandWidth: 38,
        ),
        ClockTitleMode.curvedCompact,
      );

      // Long 3-hour Study block uses full curved tangential lettering.
      expect(
        chooseClockTitleMode(
          normalTitleWidth: 72,
          compactTitleWidth: 54,
          totalArcPx: 240,
          bandWidth: 38,
        ),
        ClockTitleMode.curvedNormal,
      );
    });
  });

  testWidgets(
    'Clock24hDayView renders large spoke dial with short prayer slices and selects on ring tap',
    (tester) async {
      final cards = [
        DayCard(
          id: 'p-fajr',
          tagId: 'prayer',
          cardDate: day,
          title: 'Fajr',
          startTime: const ClockTime(hour: 5, minute: 15),
          endTime: const ClockTime(hour: 5, minute: 30),
        ),
        DayCard(
          id: 'c1',
          tagId: 'study',
          cardDate: day,
          title: 'Deep Study',
          startTime: const ClockTime(hour: 9, minute: 0),
          endTime: const ClockTime(hour: 12, minute: 0),
        ),
        DayCard(
          id: 'p-maghrib',
          tagId: 'prayer',
          cardDate: day,
          title: 'Maghrib',
          startTime: const ClockTime(hour: 18, minute: 0),
          endTime: const ClockTime(hour: 18, minute: 15),
        ),
        DayCard(
          id: 'c2',
          tagId: 'sleep',
          cardDate: day,
          title: 'Night Sleep',
          startTime: const ClockTime(hour: 23, minute: 0),
          endTime: const ClockTime(hour: 5, minute: 0),
        ),
      ];
      final tags = TagTree(const [
        Tag(id: 'prayer', name: 'Prayer', color: '#10B981', icon: 'mosque'),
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

      final dialFinder = find.byKey(const ValueKey('clock_24h_dial'));
      expect(dialFinder, findsOneWidget);
      final dialRect = tester.getRect(dialFinder);
      expect(dialRect.width, greaterThanOrEqualTo(360));

      // Legend is shown; old "Scheduled blocks" list is gone.
      expect(find.text('Outer: Day (6 AM – 6 PM)'), findsOneWidget);
      expect(find.text('Inner: Night (6 PM – 6 AM)'), findsOneWidget);
      expect(find.text('9h 30m scheduled'), findsOneWidget);
      expect(find.text('Scheduled blocks'), findsNothing);

      // Tap directly on Deep Study's outer Day arc (10:30 AM).
      final geo = Clock24hGeometry.forRadius(dialRect.width / 2.0);
      final studyAngle = Clock24hGeometry.angleForHour(10.5);
      final studyPoint = Offset(
        dialRect.center.dx + geo.outerRadius * math.cos(studyAngle),
        dialRect.center.dy + geo.outerRadius * math.sin(studyAngle),
      );
      await tester.tapAt(studyPoint);
      await tester.pumpAndSettle();

      expect(find.text('Deep Study'), findsOneWidget);
      expect(find.byTooltip('Close selection'), findsOneWidget);

      // Tap an empty outer Day slot (2:00 PM) → shows quick free-time prompt.
      final freeAngle = Clock24hGeometry.angleForHour(14.0);
      final freePoint = Offset(
        dialRect.center.dx + geo.outerRadius * math.cos(freeAngle),
        dialRect.center.dy + geo.outerRadius * math.sin(freeAngle),
      );
      await tester.tapAt(freePoint);
      await tester.pumpAndSettle();

      expect(find.text('Free time on clock'), findsOneWidget);
      expect(find.text('Add card'), findsOneWidget);
    },
  );
}
