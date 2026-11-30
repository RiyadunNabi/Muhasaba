import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/domain/habit_repository.dart';

abstract final class HabitDto {
  static Habit fromMap(Map<String, dynamic> map) {
    return Habit(
      id: map['id'] as String,
      name: map['name'] as String,
      currentStartAt: DateTime.parse(map['current_start_at'] as String)
          .toLocal(),
      isArchived: (map['is_archived'] as bool?) ?? false,
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }

  static Map<String, dynamic> toInsertMap(HabitDraft draft) => {
    'name': draft.name,
    'current_start_at': draft.currentStartAt.toUtc().toIso8601String(),
  };

  static Map<String, dynamic> toUpdateMap(Habit habit) => {
    'name': habit.name,
    'current_start_at': habit.currentStartAt.toUtc().toIso8601String(),
    'is_archived': habit.isArchived,
  };
}

abstract final class HabitStreakDto {
  static HabitStreak fromMap(Map<String, dynamic> map) {
    return HabitStreak(
      id: map['id'] as String,
      habitId: map['habit_id'] as String,
      startedAt: DateTime.parse(map['started_at'] as String).toLocal(),
      endedAt: DateTime.parse(map['ended_at'] as String).toLocal(),
      note: map['note'] as String?,
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }
}
