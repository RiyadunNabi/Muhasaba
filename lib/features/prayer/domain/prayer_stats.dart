import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/prayer/domain/prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';

/// Day-level prayer completion bucket for the calendar heatmap.
enum PrayerDayStatus { full, partial, missed, untracked }

/// Aggregated prayer statistics computed directly from `muhasaba.cards`
/// (no duplicate prayer table; spec §4.3).
class PrayerStats {
  const PrayerStats({
    required this.today,
    required this.todayStatusByPrayer,
    this.todayCardByPrayer = const {},
    required this.dailyStatus,
    required this.currentStreak,
    required this.longestStreak,
    required this.missedCount,
    required this.trackedDaysCount,
    required this.perPrayerCompletionRate,
  });

  final DateTime today;
  final Map<PrayerName, CardStatus?> todayStatusByPrayer;
  final Map<PrayerName, DayCard?> todayCardByPrayer;
  final Map<DateTime, PrayerDayStatus> dailyStatus;
  final int currentStreak;
  final int longestStreak;
  final int missedCount;
  final int trackedDaysCount;
  final Map<PrayerName, double> perPrayerCompletionRate;

  int get todayCompletedCount =>
      todayStatusByPrayer.values.where((s) => s == CardStatus.done).length;

  int get todayScheduledCount =>
      todayCardByPrayer.values.where((c) => c != null).length;

  bool get completedAllFiveToday => todayCompletedCount == 5;

  bool get allFiveScheduledToday => todayScheduledCount == 5;
}

/// Identifies the top-level `Prayer` tag and maps each [PrayerName] to its
/// matching sub-tag id (if present in [tags]).
class PrayerTagLookup {
  const PrayerTagLookup({
    required this.prayerRootId,
    required this.tagIdByPrayer,
    required this.prayerByTagId,
    required this.allPrayerTagIds,
  });

  factory PrayerTagLookup.fromTags(Iterable<Tag> tags) {
    final tree = TagTree(tags);
    Tag? root;
    for (final node in tree.buildForest()) {
      if (node.tag.name.trim().toLowerCase() == 'prayer') {
        root = node.tag;
        break;
      }
    }
    if (root == null) {
      return const PrayerTagLookup(
        prayerRootId: null,
        tagIdByPrayer: {},
        prayerByTagId: {},
        allPrayerTagIds: {},
      );
    }

    final tagIdByPrayer = <PrayerName, String>{};
    final prayerByTagId = <String, PrayerName>{};
    final subtreeIds = {root.id, ...tree.descendantIdsOf(root.id)};

    for (final id in subtreeIds) {
      final tag = tree[id];
      if (tag == null) continue;
      final normalized = tag.name.trim().toLowerCase();
      for (final prayer in PrayerName.values) {
        if (normalized == prayer.name) {
          tagIdByPrayer[prayer] = tag.id;
          prayerByTagId[tag.id] = prayer;
        }
      }
    }

    return PrayerTagLookup(
      prayerRootId: root.id,
      tagIdByPrayer: tagIdByPrayer,
      prayerByTagId: prayerByTagId,
      allPrayerTagIds: subtreeIds,
    );
  }

  final String? prayerRootId;
  final Map<PrayerName, String> tagIdByPrayer;
  final Map<String, PrayerName> prayerByTagId;
  final Set<String> allPrayerTagIds;

  /// Resolves which [PrayerName] a [DayCard] represents (by its sub-tag, or
  /// fallback to card title when tagged directly under the top-level Prayer tag).
  PrayerName? resolvePrayer(DayCard card) {
    final byTag = prayerByTagId[card.tagId];
    if (byTag != null) return byTag;
    if (card.tagId == prayerRootId) {
      final title = card.title.trim().toLowerCase();
      for (final p in PrayerName.values) {
        if (title == p.name || title.startsWith('${p.name} ')) {
          return p;
        }
      }
    }
    return null;
  }
}

/// Pure computation of [PrayerStats] from [cards] and [lookup] over a window
/// ending on [today].
PrayerStats computePrayerStats({
  required List<DayCard> cards,
  required PrayerTagLookup lookup,
  required DateTime today,
  int heatmapDays = 84,
}) {
  final todayDate = DateTime(today.year, today.month, today.day);
  final windowStart = DateTime(
    todayDate.year,
    todayDate.month,
    todayDate.day - (heatmapDays - 1),
  );

  // Group prayer statuses per calendar date (if multiple cards exist for the
  // same prayer on one day, `done` takes precedence over `pending`/`skipped`).
  final byDate = <DateTime, Map<PrayerName, CardStatus>>{};
  final todayCards = <PrayerName, DayCard>{};
  DateTime? earliestTracked;

  for (final card in cards) {
    final prayer = lookup.resolvePrayer(card);
    if (prayer == null) continue;
    final day = DateTime(
      card.cardDate.year,
      card.cardDate.month,
      card.cardDate.day,
    );
    if (day.isAfter(todayDate)) continue;
    if (earliestTracked == null || day.isBefore(earliestTracked)) {
      earliestTracked = day;
    }

    final dayMap = byDate.putIfAbsent(day, () => {});
    final prev = dayMap[prayer];
    if (prev == CardStatus.done) continue;
    if (card.status == CardStatus.done || prev == null) {
      dayMap[prayer] = card.status;
      if (day == todayDate) {
        todayCards[prayer] = card;
      }
    }
  }

  final todayMap = byDate[todayDate] ?? const <PrayerName, CardStatus>{};
  final todayStatusByPrayer = {
    for (final p in PrayerName.values) p: todayMap[p],
  };
  final todayCardByPrayer = {
    for (final p in PrayerName.values) p: todayCards[p],
  };

  // Build heatmap buckets for the requested window.
  final dailyStatus = <DateTime, PrayerDayStatus>{};
  for (var i = 0; i < heatmapDays; i++) {
    final day = DateTime(
      windowStart.year,
      windowStart.month,
      windowStart.day + i,
    );
    final entries = byDate[day];
    if (entries == null || entries.isEmpty) {
      if (earliestTracked != null &&
          !day.isBefore(earliestTracked) &&
          day.isBefore(todayDate)) {
        dailyStatus[day] = PrayerDayStatus.missed;
      } else {
        dailyStatus[day] = PrayerDayStatus.untracked;
      }
    } else {
      final doneCount = entries.values
          .where((s) => s == CardStatus.done)
          .length;
      if (doneCount >= 5) {
        dailyStatus[day] = PrayerDayStatus.full;
      } else if (doneCount > 0) {
        dailyStatus[day] = PrayerDayStatus.partial;
      } else {
        dailyStatus[day] = PrayerDayStatus.missed;
      }
    }
  }

  // Compute streaks, missed count, and per-prayer completion rate from
  // earliestTracked through todayDate.
  var longestStreak = 0;
  var runningStreak = 0;
  var missedCount = 0;
  var trackedDaysCount = 0;
  final donePerPrayer = {for (final p in PrayerName.values) p: 0};

  if (earliestTracked != null) {
    final totalSpan = todayDate.difference(earliestTracked).inDays + 1;
    trackedDaysCount = totalSpan;
    for (var offset = 0; offset < totalSpan; offset++) {
      final day = DateTime(
        earliestTracked.year,
        earliestTracked.month,
        earliestTracked.day + offset,
      );
      final entries = byDate[day] ?? const <PrayerName, CardStatus>{};
      var dayDone = 0;
      for (final p in PrayerName.values) {
        final status = entries[p];
        if (status == CardStatus.done) {
          dayDone++;
          donePerPrayer[p] = donePerPrayer[p]! + 1;
        } else if (day.isBefore(todayDate) || status == CardStatus.skipped) {
          missedCount++;
        }
      }

      if (dayDone == 5) {
        runningStreak++;
        if (runningStreak > longestStreak) longestStreak = runningStreak;
      } else if (day.isBefore(todayDate)) {
        runningStreak = 0;
      }
    }
  }

  // Current streak: consecutive full days ending today, or ending yesterday
  // while today is still in progress.
  var currentStreak = 0;
  if (earliestTracked != null) {
    final todayFull =
        todayStatusByPrayer.values.where((s) => s == CardStatus.done).length ==
        5;
    var cursor = todayFull
        ? todayDate
        : DateTime(todayDate.year, todayDate.month, todayDate.day - 1);
    while (!cursor.isBefore(earliestTracked)) {
      final entries = byDate[cursor];
      final doneCount =
          entries?.values.where((s) => s == CardStatus.done).length ?? 0;
      if (doneCount == 5) {
        currentStreak++;
        cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
      } else {
        break;
      }
    }
  }

  final perPrayerRate = {
    for (final p in PrayerName.values)
      p: trackedDaysCount == 0 ? 0.0 : donePerPrayer[p]! / trackedDaysCount,
  };

  return PrayerStats(
    today: todayDate,
    todayStatusByPrayer: todayStatusByPrayer,
    todayCardByPrayer: todayCardByPrayer,
    dailyStatus: dailyStatus,
    currentStreak: currentStreak,
    longestStreak: longestStreak,
    missedCount: missedCount,
    trackedDaysCount: trackedDaysCount,
    perPrayerCompletionRate: perPrayerRate,
  );
}

/// User-selected performing slot for a single prayer when adding it to Today.
class PrayerSlotInput {
  const PrayerSlotInput({
    required this.prayer,
    required this.performStart,
    required this.performEnd,
    this.window,
  });

  final PrayerName prayer;
  final ClockTime performStart;
  final ClockTime performEnd;
  final PrayerWindow? window;
}

/// Schedules user-chosen prayer slots into `muhasaba.cards` for [date].
///
/// Each card's `startTime` / `endTime` is the user's chosen performing slot,
/// while `note` stores the prayer's valid waqt window (`Waqt: <start> – <end>`)
/// so both are visible on the Daily Tracker card.
///
/// Idempotent per prayer: skips any prayer that already exists on [date].
class SchedulePrayerCardsForDate {
  const SchedulePrayerCardsForDate(this._repo);

  final PrayerRepository _repo;

  Future<int> call({
    required DateTime date,
    required List<PrayerSlotInput> slots,
  }) async {
    if (slots.isEmpty) return 0;
    for (final slot in slots) {
      if (slot.performEnd.totalMinutes < slot.performStart.totalMinutes) {
        throw ValidationFailure(
          '${slot.prayer.displayName} end time cannot be earlier than start time.',
        );
      }
    }

    final target = DateTime(date.year, date.month, date.day);
    final tagIds = await _repo.ensurePrayerTags();
    final existing = await _repo.fetchPrayerCardsInRange(
      startDate: target,
      endDate: target,
      prayerTagIds: tagIds.values.toSet(),
    );

    final existingTagIds = {for (final c in existing) c.tagId};
    final drafts = <PrayerCardDraft>[];

    for (final slot in slots) {
      final tagId = tagIds[slot.prayer];
      if (tagId == null || existingTagIds.contains(tagId)) continue;
      existingTagIds.add(tagId);

      final window = slot.window;
      drafts.add(
        PrayerCardDraft(
          tagId: tagId,
          cardDate: target,
          title: slot.prayer.displayName,
          startTime: slot.performStart,
          endTime: slot.performEnd,
          note: window != null ? 'Waqt: ${window.format12Hour()}' : null,
        ),
      );
    }

    if (drafts.isEmpty) return 0;
    return _repo.insertPrayerCards(drafts);
  }
}

/// Generates missing prayer cards for [date] using [PrayerTimeProvider].
///
/// Idempotent: skips any of the 5 prayers that already exist on [date].
class GeneratePrayerCardsForDate {
  const GeneratePrayerCardsForDate(this._repo, this._timeProvider);

  final PrayerRepository _repo;
  final PrayerTimeProvider _timeProvider;

  Future<int> call(DateTime date) async {
    final target = DateTime(date.year, date.month, date.day);
    final schedule = await _timeProvider.getPrayerTimes(target);
    final slots = <PrayerSlotInput>[];

    for (final prayer in PrayerName.values) {
      final start = schedule.times[prayer];
      if (start == null) continue;
      final endTotal = (start.totalMinutes + schedule.defaultDurationMinutes)
          .clamp(0, 23 * 60 + 59);
      final end = ClockTime(hour: endTotal ~/ 60, minute: endTotal % 60);
      slots.add(
        PrayerSlotInput(
          prayer: prayer,
          performStart: start,
          performEnd: end,
          window: schedule.windowFor(prayer),
        ),
      );
    }

    return SchedulePrayerCardsForDate(_repo)(date: target, slots: slots);
  }
}

class SavePrayerSettings {
  const SavePrayerSettings(this._repo);
  final PrayerRepository _repo;

  Future<PrayerSettings> call(PrayerSettings settings) {
    if (settings.defaultDurationMin < 1 || settings.defaultDurationMin > 240) {
      throw const ValidationFailure(
        'Prayer duration must be between 1 and 240 minutes.',
      );
    }
    if (settings.mode == 'auto') {
      final lat = settings.latitude;
      final lng = settings.longitude;
      if (lat == null || lng == null) {
        throw const ValidationFailure(
          'Please set your location (GPS, city preset, or coordinates) for Auto mode.',
        );
      }
      if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
        throw const ValidationFailure(
          'Latitude must be between -90 and 90, and longitude between -180 and 180.',
        );
      }
    }
    return _repo.saveSettings(settings);
  }
}
