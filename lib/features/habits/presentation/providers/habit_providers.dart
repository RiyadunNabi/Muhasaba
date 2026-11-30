import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/habits/data/supabase_habit_repository.dart';
import 'package:life_tracker/features/habits/domain/habit.dart';
import 'package:life_tracker/features/habits/domain/habit_repository.dart';
import 'package:life_tracker/features/habits/domain/habit_use_cases.dart';

/// Active [HabitRepository]. Override in tests with a fake.
final habitRepositoryProvider = Provider<HabitRepository>((ref) {
  return SupabaseHabitRepository(ref.watch(supabaseClientProvider));
});

/// Toggle for showing archived habits on the Habits screen.
class ShowArchivedHabitsNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

final showArchivedHabitsProvider =
    NotifierProvider<ShowArchivedHabitsNotifier, bool>(
      ShowArchivedHabitsNotifier.new,
    );

/// Holds all habits for the signed-in user (active + archived).
class HabitsController extends AsyncNotifier<List<Habit>> {
  @override
  Future<List<Habit>> build() async {
    final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
    if (userId == null) return const [];
    return ref
        .watch(habitRepositoryProvider)
        .fetchHabits(includeArchived: true);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () =>
          ref.read(habitRepositoryProvider).fetchHabits(includeArchived: true),
    );
  }

  Future<Habit> createHabit(HabitDraft draft) async {
    final existing = state.value ?? const <Habit>[];
    try {
      final created = await CreateHabit(ref.read(habitRepositoryProvider))(
        draft,
      );
      state = AsyncData([...existing, created]);
      return created;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<Habit> updateHabit(Habit habit) async {
    final existing = state.value ?? const <Habit>[];
    try {
      final updated = await UpdateHabit(ref.read(habitRepositoryProvider))(
        habit,
      );
      state = AsyncData([
        for (final h in existing) h.id == updated.id ? updated : h,
      ]);
      return updated;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<Habit> recordRelapse({
    required Habit habit,
    required DateTime relapsedAt,
    String? note,
  }) async {
    final existing = state.value ?? const <Habit>[];
    try {
      final updated = await RecordRelapse(ref.read(habitRepositoryProvider))(
        habit: habit,
        relapsedAt: relapsedAt,
        note: note,
      );
      state = AsyncData([
        for (final h in existing) h.id == updated.id ? updated : h,
      ]);
      ref.invalidate(habitStreaksProvider(habit.id));
      return updated;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<void> deleteHabit(String habitId) async {
    final existing = state.value ?? const <Habit>[];
    try {
      await ref.read(habitRepositoryProvider).deleteHabit(habitId);
      state = AsyncData([
        for (final h in existing)
          if (h.id != habitId) h,
      ]);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}

final habitsControllerProvider =
    AsyncNotifierProvider<HabitsController, List<Habit>>(HabitsController.new);

/// Permanent streak history for a specific habit (`muhasaba.habit_streaks`).
final habitStreaksProvider = FutureProvider.family<List<HabitStreak>, String>((
  ref,
  habitId,
) async {
  final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
  if (userId == null) return const [];
  return ref.watch(habitRepositoryProvider).fetchStreaks(habitId);
});
