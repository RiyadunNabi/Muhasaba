import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';

/// Time window granularity on the Statistics screen (spec §4.5).
enum StatsPeriod { daily, weekly, monthly }

/// Inclusive calendar date range `[start, end]`.
class StatsDateRange {
  const StatsDateRange({required this.start, required this.end});

  factory StatsDateRange.forPeriod(StatsPeriod period, DateTime anchor) {
    final d = DateTime(anchor.year, anchor.month, anchor.day);
    return switch (period) {
      StatsPeriod.daily => StatsDateRange(start: d, end: d),
      StatsPeriod.weekly => () {
        // Monday (weekday 1) through Sunday (weekday 7).
        final monday = DateTime(d.year, d.month, d.day - (d.weekday - 1));
        final sunday = DateTime(monday.year, monday.month, monday.day + 6);
        return StatsDateRange(start: monday, end: sunday);
      }(),
      StatsPeriod.monthly => StatsDateRange(
        start: DateTime(d.year, d.month),
        end: DateTime(d.year, d.month + 1, 0),
      ),
    };
  }

  final DateTime start;
  final DateTime end;

  int get dayCount => end.difference(start).inDays + 1;

  /// Shifts an anchor date forward or backward by [delta] periods.
  static DateTime shiftAnchor(StatsPeriod period, DateTime anchor, int delta) {
    final d = DateTime(anchor.year, anchor.month, anchor.day);
    return switch (period) {
      StatsPeriod.daily => DateTime(d.year, d.month, d.day + delta),
      StatsPeriod.weekly => DateTime(d.year, d.month, d.day + (7 * delta)),
      StatsPeriod.monthly => DateTime(d.year, d.month + delta),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is StatsDateRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// Time spent on a tag, with recursively rolled-up [subTags].
class TagTimeBreakdown {
  const TagTimeBreakdown({
    required this.tagId,
    required this.name,
    required this.colorHex,
    required this.minutes,
    required this.cardCount,
    this.subTags = const [],
  });

  final String tagId;
  final String name;
  final String? colorHex;
  final int minutes;
  final int cardCount;
  final List<TagTimeBreakdown> subTags;
}

/// General statistics snapshot over a [StatsDateRange].
class GeneralStats {
  const GeneralStats({
    required this.range,
    required this.totalCards,
    required this.doneCards,
    required this.skippedCards,
    required this.pendingCards,
    required this.totalMinutes,
    required this.tagBreakdowns,
    required this.minutesByDate,
  });

  final StatsDateRange range;
  final int totalCards;
  final int doneCards;
  final int skippedCards;
  final int pendingCards;
  final int totalMinutes;
  final List<TagTimeBreakdown> tagBreakdowns;
  final Map<DateTime, int> minutesByDate;

  double get completionRate => totalCards == 0 ? 0.0 : doneCards / totalCards;
}

/// Pure computation of completion rates and hierarchical tag/sub-tag time
/// rollups from [cards] and [tagTree].
GeneralStats computeGeneralStats({
  required List<DayCard> cards,
  required TagTree tagTree,
  required StatsDateRange range,
  bool completedOnly = true,
}) {
  var done = 0;
  var skipped = 0;
  var pending = 0;
  var totalMinutes = 0;

  final minutesByDate = <DateTime, int>{
    for (var i = 0; i < range.dayCount; i++)
      DateTime(range.start.year, range.start.month, range.start.day + i): 0,
  };

  // Rolled-up minutes and card counts per tag id (each card credits every
  // ancestor along its path so parent totals include all nested sub-tags).
  final rolledMinutes = <String, int>{};
  final rolledCards = <String, int>{};
  final directChildrenUsed = <String?, Set<String>>{};

  for (final card in cards) {
    switch (card.status) {
      case CardStatus.done:
        done++;
      case CardStatus.skipped:
        skipped++;
      case CardStatus.pending:
        pending++;
    }

    if (completedOnly && card.status != CardStatus.done) continue;

    final mins = card.durationMinutes ?? 0;
    totalMinutes += mins;

    final day = DateTime(
      card.cardDate.year,
      card.cardDate.month,
      card.cardDate.day,
    );
    if (minutesByDate.containsKey(day)) {
      minutesByDate[day] = minutesByDate[day]! + mins;
    }

    final path = tagTree.pathTo(card.tagId);
    if (path.isEmpty) {
      rolledMinutes[card.tagId] = (rolledMinutes[card.tagId] ?? 0) + mins;
      rolledCards[card.tagId] = (rolledCards[card.tagId] ?? 0) + 1;
      directChildrenUsed.putIfAbsent(null, () => {}).add(card.tagId);
    } else {
      for (var i = 0; i < path.length; i++) {
        final node = path[i];
        final parentKey = i == 0 ? null : path[i - 1].id;
        rolledMinutes[node.id] = (rolledMinutes[node.id] ?? 0) + mins;
        rolledCards[node.id] = (rolledCards[node.id] ?? 0) + 1;
        directChildrenUsed.putIfAbsent(parentKey, () => {}).add(node.id);
      }
    }
  }

  List<TagTimeBreakdown> buildLevel(String? parentId) {
    final ids = directChildrenUsed[parentId] ?? const <String>{};
    final items = <TagTimeBreakdown>[
      for (final id in ids)
        TagTimeBreakdown(
          tagId: id,
          name: tagTree[id]?.name ?? 'Deleted tag',
          colorHex: tagTree.effectiveColor(id),
          minutes: rolledMinutes[id] ?? 0,
          cardCount: rolledCards[id] ?? 0,
          subTags: buildLevel(id),
        ),
    ];
    items.sort((a, b) {
      final cmp = b.minutes.compareTo(a.minutes);
      if (cmp != 0) return cmp;
      final cardCmp = b.cardCount.compareTo(a.cardCount);
      if (cardCmp != 0) return cardCmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return items;
  }

  return GeneralStats(
    range: range,
    totalCards: cards.length,
    doneCards: done,
    skippedCards: skipped,
    pendingCards: pending,
    totalMinutes: totalMinutes,
    tagBreakdowns: buildLevel(null),
    minutesByDate: minutesByDate,
  );
}

/// Formats a minute count like `3h 20m`, `45m`, or `0m`.
String formatTrackedMinutes(int minutes) {
  if (minutes <= 0) return '0m';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h > 0 && m > 0) return '${h}h ${m}m';
  if (h > 0) return '${h}h';
  return '${m}m';
}
