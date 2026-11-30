import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/prayer/data/supabase_prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/manual_prayer_time_provider.dart';
import 'package:life_tracker/features/prayer/domain/prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_stats.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/shared/data/cards_revision_provider.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// Active [PrayerRepository]. Override in tests with a fake.
final prayerRepositoryProvider = Provider<PrayerRepository>((ref) {
  return SupabasePrayerRepository(ref.watch(supabaseClientProvider));
});

/// Pluggable [PrayerTimeProvider] (spec §4.3).
///
/// Swap `ManualPrayerTimeProvider` for `AutoPrayerTimeProvider` here in a
/// future update without touching any caller.
final prayerTimeProviderProvider = Provider<PrayerTimeProvider>((ref) {
  return ManualPrayerTimeProvider(ref.watch(prayerRepositoryProvider));
});

/// User's prayer time configuration (`muhasaba.prayer_settings`).
class PrayerSettingsController extends AsyncNotifier<PrayerSettings> {
  @override
  Future<PrayerSettings> build() async {
    final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
    if (userId == null) return PrayerSettings.defaults();
    return ref.watch(prayerRepositoryProvider).fetchSettings();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(prayerRepositoryProvider).fetchSettings(),
    );
  }

  Future<PrayerSettings> save(PrayerSettings settings) async {
    try {
      final saved = await SavePrayerSettings(
        ref.read(prayerRepositoryProvider),
      )(settings);
      state = AsyncData(saved);
      return saved;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}

final prayerSettingsControllerProvider =
    AsyncNotifierProvider<PrayerSettingsController, PrayerSettings>(
      PrayerSettingsController.new,
    );

/// Computes [PrayerStats] over the last 90 days directly from `muhasaba.cards`.
final prayerStatsProvider = FutureProvider<PrayerStats>((ref) async {
  final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  if (userId == null) {
    return computePrayerStats(
      cards: const [],
      lookup: const PrayerTagLookup(
        prayerRootId: null,
        tagIdByPrayer: {},
        prayerByTagId: {},
        allPrayerTagIds: {},
      ),
      today: today,
    );
  }

  // Re-compute whenever daily cards or tags change.
  ref.watch(cardsRevisionProvider);
  final tags = await ref.watch(tagCatalogProvider.future);
  final lookup = PrayerTagLookup.fromTags(tags);
  final start = DateTime(today.year, today.month, today.day - 180);

  final cards = lookup.allPrayerTagIds.isEmpty
      ? const <DayCard>[]
      : await ref
            .watch(prayerRepositoryProvider)
            .fetchPrayerCardsInRange(
              startDate: start,
              endDate: today,
              prayerTagIds: lookup.allPrayerTagIds,
            );

  return computePrayerStats(cards: cards, lookup: lookup, today: today);
});

/// Action controller for generating today's 5 prayer cards.
class PrayerGeneratorController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<int> generateTodayCards() async {
    state = const AsyncLoading();
    try {
      final count = await GeneratePrayerCardsForDate(
        ref.read(prayerRepositoryProvider),
        ref.read(prayerTimeProviderProvider),
      )(DateTime.now());
      ref.invalidate(tagCatalogProvider);
      ref.read(cardsRevisionProvider.notifier).bump();
      state = const AsyncData(null);
      return count;
    } catch (e, st) {
      final failure = mapErrorToFailure(e);
      state = AsyncError(failure, st);
      throw failure;
    }
  }
}

final prayerGeneratorControllerProvider =
    AsyncNotifierProvider<PrayerGeneratorController, void>(
      PrayerGeneratorController.new,
    );
