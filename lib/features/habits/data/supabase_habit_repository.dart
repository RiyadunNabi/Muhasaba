import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/habits/data/habit_dto.dart';
import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/domain/habit_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed [HabitRepository] targeting `muhasaba.habits` and
/// `muhasaba.habit_streaks`.
class SupabaseHabitRepository implements HabitRepository {
  const SupabaseHabitRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Habit>> fetchHabits({bool includeArchived = false}) async {
    try {
      final base = _client.from('habits').select();
      final filtered = includeArchived ? base : base.eq('is_archived', false);
      final rows = await filtered.order('created_at', ascending: true);
      return [for (final row in rows) HabitDto.fromMap(row)];
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<List<HabitStreak>> fetchStreaks(String habitId) async {
    try {
      final rows = await _client
          .from('habit_streaks')
          .select()
          .eq('habit_id', habitId)
          .order('ended_at', ascending: false);
      return [for (final row in rows) HabitStreakDto.fromMap(row)];
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<Habit> createHabit(HabitDraft draft) async {
    try {
      final row = await _client
          .from('habits')
          .insert(HabitDto.toInsertMap(draft))
          .select()
          .single();
      return HabitDto.fromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<Habit> updateHabit(Habit habit) async {
    try {
      final row = await _client
          .from('habits')
          .update(HabitDto.toUpdateMap(habit))
          .eq('id', habit.id)
          .select()
          .single();
      return HabitDto.fromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<Habit> recordRelapse({
    required Habit habit,
    required DateTime relapsedAt,
    String? note,
  }) async {
    try {
      await _client.from('habit_streaks').insert({
        'habit_id': habit.id,
        'started_at': habit.currentStartAt.toUtc().toIso8601String(),
        'ended_at': relapsedAt.toUtc().toIso8601String(),
        'note': note,
      });

      final updatedRow = await _client
          .from('habits')
          .update({'current_start_at': relapsedAt.toUtc().toIso8601String()})
          .eq('id', habit.id)
          .select()
          .single();
      return HabitDto.fromMap(updatedRow);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<void> deleteHabit(String habitId) async {
    try {
      await _client.from('habits').delete().eq('id', habitId);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}
