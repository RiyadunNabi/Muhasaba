import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/domain/habit_repository.dart';

abstract final class HabitRules {
  static const maxNameLength = 80;

  static String validateName(String raw) {
    final name = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      throw const ValidationFailure('Habit name cannot be empty.');
    }
    if (name.length > maxNameLength) {
      throw const ValidationFailure(
        'Habit name must be at most $maxNameLength characters.',
      );
    }
    return name;
  }

  static String? normalizeNote(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// Computes current, best, average streak and relapse count from [habit] and
/// its permanently saved [streaks].
HabitStats computeHabitStats({
  required Habit habit,
  required List<HabitStreak> streaks,
  required DateTime now,
}) {
  final rawCurrent = now.difference(habit.currentStartAt);
  final current = rawCurrent.isNegative ? Duration.zero : rawCurrent;

  var best = current;
  var totalSeconds = current.inSeconds;
  for (final s in streaks) {
    final dur = s.duration;
    if (dur > best) best = dur;
    totalSeconds += dur.inSeconds;
  }

  // Average across finished streaks + current streak so it's meaningful even
  // before any relapse occurs.
  final count = streaks.length + 1;
  final average = Duration(seconds: totalSeconds ~/ count);

  return HabitStats(
    currentStreak: current,
    bestStreak: best,
    averageStreak: average,
    relapseCount: streaks.length,
  );
}

class CreateHabit {
  const CreateHabit(this._repo);
  final HabitRepository _repo;

  Future<Habit> call(HabitDraft draft) {
    final name = HabitRules.validateName(draft.name);
    return _repo.createHabit(
      HabitDraft(name: name, currentStartAt: draft.currentStartAt),
    );
  }
}

class UpdateHabit {
  const UpdateHabit(this._repo);
  final HabitRepository _repo;

  Future<Habit> call(Habit habit) {
    final name = HabitRules.validateName(habit.name);
    return _repo.updateHabit(habit.copyWith(name: name));
  }
}

class RecordRelapse {
  const RecordRelapse(this._repo);
  final HabitRepository _repo;

  Future<Habit> call({
    required Habit habit,
    required DateTime relapsedAt,
    String? note,
  }) {
    final safeRelapse = relapsedAt.isBefore(habit.currentStartAt)
        ? habit.currentStartAt
        : relapsedAt;
    return _repo.recordRelapse(
      habit: habit,
      relapsedAt: safeRelapse,
      note: HabitRules.normalizeNote(note),
    );
  }
}
