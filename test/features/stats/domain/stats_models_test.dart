import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/features/stats/domain/stats_models.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';

void main() {
  test(
    'StatsDateRange computes daily, weekly (Mon–Sun), and monthly ranges',
    () {
      // 2026-11-30 is a Monday.
      final anchor = DateTime(2026, 12, 2); // Wednesday
      final daily = StatsDateRange.forPeriod(StatsPeriod.daily, anchor);
      expect(daily.start, DateTime(2026, 12, 2));
      expect(daily.end, DateTime(2026, 12, 2));

      final weekly = StatsDateRange.forPeriod(StatsPeriod.weekly, anchor);
      expect(weekly.start, DateTime(2026, 11, 30));
      expect(weekly.end, DateTime(2026, 12, 6));
      expect(weekly.dayCount, 7);

      final monthly = StatsDateRange.forPeriod(StatsPeriod.monthly, anchor);
      expect(monthly.start, DateTime(2026, 12));
      expect(monthly.end, DateTime(2026, 12, 31));
      expect(monthly.dayCount, 31);
    },
  );

  test(
    'computeGeneralStats rolls up sub-tag time and computes completion rate',
    () {
      final tagTree = TagTree(const [
        Tag(id: 'study', name: 'Study', color: '#3B82F6'),
        Tag(id: 'coding', name: 'Coding', parentId: 'study'),
        Tag(id: 'algo', name: 'Algorithms', parentId: 'coding'),
        Tag(id: 'eating', name: 'Eating', color: '#F59E0B'),
      ]);

      final day = DateTime(2026, 11, 30);
      final range = StatsDateRange.forPeriod(StatsPeriod.daily, day);
      final cards = [
        DayCard(
          id: '1',
          tagId: 'algo',
          cardDate: day,
          title: 'DP',
          startTime: const ClockTime(hour: 9, minute: 0),
          endTime: const ClockTime(hour: 10, minute: 30), // 90m
          status: CardStatus.done,
        ),
        DayCard(
          id: '2',
          tagId: 'coding',
          cardDate: day,
          title: 'Flutter',
          startTime: const ClockTime(hour: 11, minute: 0),
          endTime: const ClockTime(hour: 11, minute: 30), // 30m
          status: CardStatus.done,
        ),
        DayCard(
          id: '3',
          tagId: 'eating',
          cardDate: day,
          title: 'Breakfast',
          startTime: const ClockTime(hour: 7, minute: 0),
          endTime: const ClockTime(hour: 7, minute: 30), // 30m
        ),
        DayCard(
          id: '4',
          tagId: 'eating',
          cardDate: day,
          title: 'Snack',
          status: CardStatus.skipped,
        ),
      ];

      final doneOnly = computeGeneralStats(
        cards: cards,
        tagTree: tagTree,
        range: range,
      );
      expect(doneOnly.totalCards, 4);
      expect(doneOnly.doneCards, 2);
      expect(doneOnly.pendingCards, 1);
      expect(doneOnly.skippedCards, 1);
      expect(doneOnly.completionRate, 0.5);
      expect(doneOnly.totalMinutes, 120);

      // Study rolls up Coding (30m) + Algorithms (90m) = 120m.
      final study = doneOnly.tagBreakdowns.single;
      expect(study.tagId, 'study');
      expect(study.minutes, 120);
      expect(study.subTags.single.tagId, 'coding');
      expect(study.subTags.single.minutes, 120);
      expect(study.subTags.single.subTags.single.tagId, 'algo');
      expect(study.subTags.single.subTags.single.minutes, 90);

      // Including planned cards adds Breakfast (30m) = 150m.
      final allPlanned = computeGeneralStats(
        cards: cards,
        tagTree: tagTree,
        range: range,
        completedOnly: false,
      );
      expect(allPlanned.totalMinutes, 150);
      expect(allPlanned.tagBreakdowns.length, 2);
    },
  );
}
