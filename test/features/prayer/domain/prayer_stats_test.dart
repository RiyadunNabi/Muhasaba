import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/prayer/domain/manual_prayer_time_provider.dart';
import 'package:life_tracker/features/prayer/domain/prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_stats.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';

class _FakePrayerRepository implements PrayerRepository {
  _FakePrayerRepository([List<DayCard> initial = const []])
    : cards = [...initial];

  PrayerSettings settings = PrayerSettings.defaults();
  final List<DayCard> cards;
  int _nextId = 1;

  @override
  Future<PrayerSettings> fetchSettings() async => settings;

  @override
  Future<PrayerSettings> saveSettings(PrayerSettings s) async {
    settings = s;
    return s;
  }

  @override
  Future<Map<PrayerName, String>> ensurePrayerTags() async => {
    for (final p in PrayerName.values) p: 'tag-${p.name}',
  };

  @override
  Future<List<DayCard>> fetchPrayerCardsInRange({
    required DateTime startDate,
    required DateTime endDate,
    required Set<String> prayerTagIds,
  }) async {
    return [
      for (final c in cards)
        if (prayerTagIds.contains(c.tagId) &&
            !c.cardDate.isBefore(startDate) &&
            !c.cardDate.isAfter(endDate))
          c,
    ];
  }

  @override
  Future<int> insertPrayerCards(List<PrayerCardDraft> drafts) async {
    for (final d in drafts) {
      cards.add(
        DayCard(
          id: 'p-${_nextId++}',
          tagId: d.tagId,
          cardDate: d.cardDate,
          title: d.title,
          startTime: d.startTime,
          endTime: d.endTime,
          note: d.note,
        ),
      );
    }
    return drafts.length;
  }
}

void main() {
  const tags = [
    Tag(id: 'root-prayer', name: 'Prayer', color: '#10B981'),
    Tag(id: 'tag-fajr', name: 'Fajr', parentId: 'root-prayer'),
    Tag(id: 'tag-dhuhr', name: 'Dhuhr', parentId: 'root-prayer'),
    Tag(id: 'tag-asr', name: 'Asr', parentId: 'root-prayer'),
    Tag(id: 'tag-maghrib', name: 'Maghrib', parentId: 'root-prayer'),
    Tag(id: 'tag-isha', name: 'Isha', parentId: 'root-prayer'),
  ];

  final lookup = PrayerTagLookup.fromTags(tags);
  final today = DateTime(2026, 11, 30);

  DayCard prayerCard(DateTime day, PrayerName p, CardStatus status) => DayCard(
    id: '${day.toIso8601String()}-${p.name}',
    tagId: 'tag-${p.name}',
    cardDate: day,
    title: p.displayName,
    status: status,
  );

  List<DayCard> fullDay(DateTime day) => [
    for (final p in PrayerName.values) prayerCard(day, p, CardStatus.done),
  ];

  test('computes streaks, missed count, heatmap, and per-prayer rates', () {
    final day1 = DateTime(2026, 11, 27); // full (5/5)
    final day2 = DateTime(2026, 11, 28); // partial (3/5 -> 2 missed)
    final day3 = DateTime(2026, 11, 29); // full (5/5)
    // today: 2 done so far -> current streak stays 1 from yesterday!
    final cards = [
      ...fullDay(day1),
      prayerCard(day2, PrayerName.fajr, CardStatus.done),
      prayerCard(day2, PrayerName.dhuhr, CardStatus.done),
      prayerCard(day2, PrayerName.asr, CardStatus.done),
      prayerCard(day2, PrayerName.maghrib, CardStatus.skipped),
      prayerCard(day2, PrayerName.isha, CardStatus.pending),
      ...fullDay(day3),
      prayerCard(today, PrayerName.fajr, CardStatus.done),
      prayerCard(today, PrayerName.dhuhr, CardStatus.done),
    ];

    final stats = computePrayerStats(
      cards: cards,
      lookup: lookup,
      today: today,
      heatmapDays: 14,
    );

    expect(stats.todayCompletedCount, 2);
    expect(stats.completedAllFiveToday, isFalse);
    expect(stats.currentStreak, 1);
    expect(stats.longestStreak, 1);
    expect(stats.missedCount, 2); // Maghrib + Isha on day2
    expect(stats.dailyStatus[day1], PrayerDayStatus.full);
    expect(stats.dailyStatus[day2], PrayerDayStatus.partial);
    expect(stats.dailyStatus[day3], PrayerDayStatus.full);
    expect(stats.perPrayerCompletionRate[PrayerName.fajr], 1.0);
    expect(stats.perPrayerCompletionRate[PrayerName.isha], 0.5);
  });

  test('completing all 5 prayers today extends current and longest streak', () {
    final yesterday = DateTime(2026, 11, 29);
    final stats = computePrayerStats(
      cards: [...fullDay(yesterday), ...fullDay(today)],
      lookup: lookup,
      today: today,
    );

    expect(stats.completedAllFiveToday, isTrue);
    expect(stats.allFiveScheduledToday, isTrue);
    expect(stats.todayCardByPrayer[PrayerName.dhuhr], isNotNull);
    expect(stats.currentStreak, 2);
    expect(stats.longestStreak, 2);
    expect(stats.missedCount, 0);
  });

  test('SchedulePrayerCardsForDate stores manual slot and waqt note', () async {
    final repo = _FakePrayerRepository();
    final schedule = SchedulePrayerCardsForDate(repo);

    final added = await schedule(
      date: today,
      slots: const [
        PrayerSlotInput(
          prayer: PrayerName.dhuhr,
          performStart: ClockTime(hour: 13, minute: 15),
          performEnd: ClockTime(hour: 13, minute: 35),
          window: PrayerWindow(
            start: ClockTime(hour: 11, minute: 48),
            end: ClockTime(hour: 15, minute: 35),
          ),
        ),
      ],
    );

    expect(added, 1);
    expect(repo.cards.length, 1);
    final card = repo.cards.single;
    expect(card.title, 'Dhuhr');
    expect(card.startTime, const ClockTime(hour: 13, minute: 15));
    expect(card.endTime, const ClockTime(hour: 13, minute: 35));
    expect(card.note, 'Waqt: 11:48 AM – 3:35 PM');

    // Idempotent for already-scheduled prayer.
    expect(
      await schedule(
        date: today,
        slots: const [
          PrayerSlotInput(
            prayer: PrayerName.dhuhr,
            performStart: ClockTime(hour: 14, minute: 0),
            performEnd: ClockTime(hour: 14, minute: 20),
          ),
        ],
      ),
      0,
    );

    // Rejects end earlier than start.
    await expectLater(
      schedule(
        date: today,
        slots: const [
          PrayerSlotInput(
            prayer: PrayerName.asr,
            performStart: ClockTime(hour: 16, minute: 30),
            performEnd: ClockTime(hour: 16, minute: 0),
          ),
        ],
      ),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test(
    'GeneratePrayerCardsForDate is idempotent and attaches waqt note',
    () async {
      final repo = _FakePrayerRepository();
      final timeProvider = ManualPrayerTimeProvider(repo);
      final generate = GeneratePrayerCardsForDate(repo, timeProvider);

      expect(await generate(today), 5);
      expect(repo.cards.length, 5);
      expect(
        repo.cards.every((c) => c.note?.startsWith('Waqt: ') ?? false),
        isTrue,
      );

      // Calling again on the same day creates 0 duplicates.
      expect(await generate(today), 0);
      expect(repo.cards.length, 5);
    },
  );

  test('SavePrayerSettings rejects out-of-range duration', () {
    final repo = _FakePrayerRepository();
    expect(
      () => SavePrayerSettings(repo)(
        PrayerSettings.defaults().copyWith(defaultDurationMin: 0),
      ),
      throwsA(isA<ValidationFailure>()),
    );
  });
}
