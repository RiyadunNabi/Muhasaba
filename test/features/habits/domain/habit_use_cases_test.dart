import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/domain/habit_repository.dart';
import 'package:life_tracker/features/habits/domain/habit_use_cases.dart';

class _FakeHabitRepository implements HabitRepository {
  final List<Habit> habits = [];
  final List<HabitStreak> streaks = [];
  int _nextId = 1;

  @override
  Future<List<Habit>> fetchHabits({bool includeArchived = false}) async =>
      habits.where((h) => includeArchived || !h.isArchived).toList();

  @override
  Future<List<HabitStreak>> fetchStreaks(String habitId) async =>
      streaks.where((s) => s.habitId == habitId).toList();

  @override
  Future<Habit> createHabit(HabitDraft draft) async {
    final h = Habit(
      id: 'h-${_nextId++}',
      name: draft.name,
      currentStartAt: draft.currentStartAt,
    );
    habits.add(h);
    return h;
  }

  @override
  Future<Habit> updateHabit(Habit habit) async {
    final i = habits.indexWhere((h) => h.id == habit.id);
    habits[i] = habit;
    return habit;
  }

  @override
  Future<Habit> recordRelapse({
    required Habit habit,
    required DateTime relapsedAt,
    String? note,
  }) async {
    streaks.insert(
      0,
      HabitStreak(
        id: 's-${_nextId++}',
        habitId: habit.id,
        startedAt: habit.currentStartAt,
        endedAt: relapsedAt,
        note: note,
      ),
    );
    final updated = habit.copyWith(currentStartAt: relapsedAt);
    final i = habits.indexWhere((h) => h.id == habit.id);
    habits[i] = updated;
    return updated;
  }

  @override
  Future<void> deleteHabit(String habitId) async {
    habits.removeWhere((h) => h.id == habitId);
  }
}

void main() {
  test('CreateHabit validates and trims name', () async {
    final repo = _FakeHabitRepository();
    final created = await CreateHabit(repo)(
      HabitDraft(
        name: '  Scrolling   Facebook ',
        currentStartAt: DateTime(2026, 11, 20),
      ),
    );
    expect(created.name, 'Scrolling Facebook');

    expect(
      () => CreateHabit(repo)(
        HabitDraft(name: '   ', currentStartAt: DateTime(2026, 11, 20)),
      ),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test('RecordRelapse saves finished streak and resets timer', () async {
    final repo = _FakeHabitRepository();
    final start = DateTime(2026, 11, 20, 8);
    final relapse = DateTime(2026, 11, 25, 20);
    final habit = await CreateHabit(repo)(
      HabitDraft(name: 'Reels', currentStartAt: start),
    );

    final updated = await RecordRelapse(repo)(
      habit: habit,
      relapsedAt: relapse,
      note: '  Late night boredom  ',
    );
    expect(updated.currentStartAt, relapse);
    expect(repo.streaks.single.startedAt, start);
    expect(repo.streaks.single.endedAt, relapse);
    expect(repo.streaks.single.note, 'Late night boredom');
  });

  test('computeHabitStats calculates current, best, average, and relapses', () {
    final now = DateTime(2026, 11, 30, 12);
    final habit = Habit(
      id: 'h1',
      name: 'Facebook',
      currentStartAt: DateTime(2026, 11, 28, 12), // 2 days current
    );
    final streaks = [
      HabitStreak(
        id: 's1',
        habitId: 'h1',
        startedAt: DateTime(2026, 11, 20, 12),
        endedAt: DateTime(2026, 11, 26, 12), // 6 days best
      ),
      HabitStreak(
        id: 's2',
        habitId: 'h1',
        startedAt: DateTime(2026, 11, 16, 12),
        endedAt: DateTime(2026, 11, 20, 12), // 4 days
      ),
    ];

    final stats = computeHabitStats(habit: habit, streaks: streaks, now: now);
    expect(stats.currentStreak, const Duration(days: 2));
    expect(stats.bestStreak, const Duration(days: 6));
    expect(stats.averageStreak, const Duration(days: 4)); // (2 + 6 + 4) / 3
    expect(stats.relapseCount, 2);
  });

  test('formatCompactDuration formats days, hours, minutes, seconds', () {
    expect(formatCompactDuration(const Duration(days: 3, hours: 5)), '3d 5h');
    expect(
      formatCompactDuration(const Duration(hours: 2, minutes: 15)),
      '2h 15m',
    );
    expect(
      formatCompactDuration(const Duration(minutes: 4, seconds: 9)),
      '4m 9s',
    );
    expect(formatCompactDuration(const Duration(seconds: 42)), '42s');
  });
}
