import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/prayer/data/geolocator_location_service.dart';
import 'package:life_tracker/features/prayer/data/supabase_prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/auto_prayer_time_provider.dart';
import 'package:life_tracker/features/prayer/domain/location_service.dart';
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

/// Device GPS location service. Override in tests with a fake.
final locationServiceProvider = Provider<LocationService>(
  (ref) => const GeolocatorLocationService(),
);

/// Pluggable [PrayerTimeProvider] (spec §4.3).
///
/// Automatically uses [AutoPrayerTimeProvider] when `prayer_settings.mode == 'auto'`
/// or manual times when `mode == 'manual'`.
final prayerTimeProviderProvider = Provider<PrayerTimeProvider>((ref) {
  return ConfigurablePrayerTimeProvider(ref.watch(prayerRepositoryProvider));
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

/// Resolves the prayer schedule (auto-calculated or manual) for [date] from
/// [settings].
DailyPrayerTimes resolveDailyPrayerSchedule(
  PrayerSettings settings,
  DateTime date,
) {
  final day = DateTime(date.year, date.month, date.day);
  if (settings.mode == 'auto' &&
      settings.latitude != null &&
      settings.longitude != null) {
    return AutoPrayerTimeProvider.fromSettings(settings, date: day);
  }
  return DailyPrayerTimes(
    date: day,
    times: settings.times,
    defaultDurationMinutes: settings.defaultDurationMin,
  );
}

/// Today's resolved prayer schedule (auto-calculated or manual depending on
/// saved settings), used to display times on the Prayer tab.
final todayPrayerScheduleProvider = Provider<DailyPrayerTimes?>((ref) {
  final settings = ref.watch(prayerSettingsControllerProvider).value;
  if (settings == null) return null;
  return resolveDailyPrayerSchedule(settings, DateTime.now());
});

/// Computes [PrayerStats] over the last 180 days directly from `muhasaba.cards`.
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

/// Action controller for generating or manually scheduling today's prayer cards.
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

  Future<int> scheduleTodayCards({
    required List<PrayerSlotInput> slots,
    bool rememberPreferredTimes = true,
  }) async {
    state = const AsyncLoading();
    try {
      final count = await SchedulePrayerCardsForDate(
        ref.read(prayerRepositoryProvider),
      )(date: DateTime.now(), slots: slots);

      if (rememberPreferredTimes && slots.isNotEmpty) {
        final current = ref.read(prayerSettingsControllerProvider).value;
        if (current != null && current.mode == 'auto') {
          final updatedTimes = Map<PrayerName, ClockTime>.from(current.times);
          for (final slot in slots) {
            updatedTimes[slot.prayer] = slot.performStart;
          }
          try {
            await ref
                .read(prayerSettingsControllerProvider.notifier)
                .save(current.copyWith(times: updatedTimes));
          } catch (_) {
            // Card scheduling already succeeded; keep preferred-time save
            // best-effort so we never discard the created cards.
          }
        }
      }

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
