import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/stats/data/supabase_stats_repository.dart';
import 'package:life_tracker/features/stats/domain/stats_models.dart';
import 'package:life_tracker/features/stats/domain/stats_repository.dart';
import 'package:life_tracker/shared/data/cards_revision_provider.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/tag_tree.dart';

/// Active [StatsRepository]. Override in tests with a fake.
final statsRepositoryProvider = Provider<StatsRepository>((ref) {
  return SupabaseStatsRepository(ref.watch(supabaseClientProvider));
});

class StatsPeriodNotifier extends Notifier<StatsPeriod> {
  @override
  StatsPeriod build() => StatsPeriod.weekly;

  void setPeriod(StatsPeriod period) => state = period;
}

final statsPeriodProvider = NotifierProvider<StatsPeriodNotifier, StatsPeriod>(
  StatsPeriodNotifier.new,
);

class StatsAnchorDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void shift(StatsPeriod period, int delta) {
    state = StatsDateRange.shiftAnchor(period, state, delta);
  }

  void resetToday() {
    final now = DateTime.now();
    state = DateTime(now.year, now.month, now.day);
  }
}

final statsAnchorDateProvider =
    NotifierProvider<StatsAnchorDateNotifier, DateTime>(
      StatsAnchorDateNotifier.new,
    );

class StatsCompletedOnlyNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void setCompletedOnly(bool value) => state = value;
}

final statsCompletedOnlyProvider =
    NotifierProvider<StatsCompletedOnlyNotifier, bool>(
      StatsCompletedOnlyNotifier.new,
    );

/// Computes [GeneralStats] for the selected period and date range.
final generalStatsProvider = FutureProvider<GeneralStats>((ref) async {
  final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
  final period = ref.watch(statsPeriodProvider);
  final anchor = ref.watch(statsAnchorDateProvider);
  final completedOnly = ref.watch(statsCompletedOnlyProvider);
  final range = StatsDateRange.forPeriod(period, anchor);

  if (userId == null) {
    return computeGeneralStats(
      cards: const [],
      tagTree: TagTree(const []),
      range: range,
      completedOnly: completedOnly,
    );
  }

  ref.watch(cardsRevisionProvider);
  final tags = await ref.watch(tagCatalogProvider.future);
  final cards = await ref
      .watch(statsRepositoryProvider)
      .fetchCardsInRange(startDate: range.start, endDate: range.end);

  return computeGeneralStats(
    cards: cards,
    tagTree: TagTree(tags),
    range: range,
    completedOnly: completedOnly,
  );
});
