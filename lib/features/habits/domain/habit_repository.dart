import 'package:life_tracker/features/habits/domain/habit.dart';

class HabitDraft {
  const HabitDraft({required this.name, required this.currentStartAt});

  final String name;
  final DateTime currentStartAt;
}

/// Contract for habit tracking and permanent streak history.
abstract interface class HabitRepository {
  Future<List<Habit>> fetchHabits({bool includeArchived = false});

  Future<List<HabitStreak>> fetchStreaks(String habitId);

  Future<Habit> createHabit(HabitDraft draft);

  Future<Habit> updateHabit(Habit habit);

  /// Saves the finished streak `[habit.currentStartAt, relapsedAt]` and resets
  /// the habit's `current_start_at` to [relapsedAt].
  Future<Habit> recordRelapse({
    required Habit habit,
    required DateTime relapsedAt,
    String? note,
  });

  Future<void> deleteHabit(String habitId);
}
