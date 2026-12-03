import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/domain/habit_repository.dart';
import 'package:life_tracker/features/habits/presentation/providers/habit_providers.dart';
import 'package:life_tracker/features/habits/presentation/screens/habits_screen.dart';
import 'package:material_ui/material_ui.dart';

class _FakeHabitRepo implements HabitRepository {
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
    streaks.add(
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
  Future<void> deleteHabit(String habitId) async =>
      habits.removeWhere((h) => h.id == habitId);
}

void main() {
  testWidgets('HabitsScreen creates a habit and logs a relapse', (
    tester,
  ) async {
    final repo = _FakeHabitRepo();

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          currentAuthUserProvider.overrideWithValue(const AuthUser(id: 'u1')),
          habitRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: HabitsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No habits tracked yet'), findsOneWidget);

    await tester.tap(find.byTooltip('New habit'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'Scrolling Facebook');
    await tester.tap(find.text('Start tracking'));
    await tester.pumpAndSettle();

    expect(find.text('I commit to quit:'), findsOneWidget);
    expect(find.text('Scrolling Facebook'), findsOneWidget);
    expect(find.text('Abstinence Time'), findsOneWidget);
    expect(find.text('1 day'), findsOneWidget);

    await tester.tap(find.byTooltip('Habit actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log relapse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset timer'));
    await tester.pumpAndSettle();

    expect(repo.streaks.length, 1);
  });

  test('HabitMilestone computes 50 days and 84% for 42d 11h 40m 23s', () {
    final milestone = HabitMilestone.forDuration(
      const Duration(days: 42, hours: 11, minutes: 40, seconds: 23),
    );
    expect(milestone.targetDays, 50);
    expect(milestone.label, '50 days');
    expect(milestone.percent, 84);
  });
}
