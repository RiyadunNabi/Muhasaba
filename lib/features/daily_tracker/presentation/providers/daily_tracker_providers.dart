import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/daily_tracker/data/auto_templates_store.dart';
import 'package:life_tracker/features/daily_tracker/data/supabase_card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/data/supabase_daily_card_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_card_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/day_view.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/list_view/list_day_view.dart';
import 'package:life_tracker/features/daily_tracker/presentation/day_views/timeline_view/timeline_day_view.dart';
import 'package:life_tracker/shared/data/cards_revision_provider.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// Active [DailyCardRepository]. Override in tests with a fake.
final dailyCardRepositoryProvider = Provider<DailyCardRepository>((ref) {
  return SupabaseDailyCardRepository(ref.watch(supabaseClientProvider));
});

/// Active [CardTemplateRepository]. Override in tests with a fake.
final cardTemplateRepositoryProvider = Provider<CardTemplateRepository>((ref) {
  return SupabaseCardTemplateRepository(ref.watch(supabaseClientProvider));
});

/// Registered day view implementations for the Daily tab (Hourly Timeline is
/// the default; Card List stays one tap away in the Daily AppBar).
final dayViewsProvider = Provider<List<DayView>>(
  (ref) => const [TimelineDayView(), ListDayView()],
);

/// Currently selected calendar day on the Daily Tracker screen.
class SelectedDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => dateOnly(DateTime.now());

  void setDate(DateTime date) => state = dateOnly(date);

  void goToToday() => state = dateOnly(DateTime.now());

  void previousDay() =>
      state = DateTime(state.year, state.month, state.day - 1);

  void nextDay() => state = DateTime(state.year, state.month, state.day + 1);
}

final selectedDateProvider = NotifierProvider<SelectedDateNotifier, DateTime>(
  SelectedDateNotifier.new,
);

/// Persisted `profiles.preferred_day_view` id (default `'timeline'`).
class PreferredDayViewNotifier extends Notifier<String> {
  @override
  String build() {
    final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
    final configured = ref.watch(isSupabaseConfiguredProvider);
    if (userId != null && configured) {
      // Load persisted preference asynchronously without blocking initial render.
      unawaited(
        Future<void>(() async {
          try {
            final row = await ref
                .read(supabaseClientProvider)
                .from('profiles')
                .select('preferred_day_view')
                .eq('id', userId)
                .maybeSingle();
            final saved = row?['preferred_day_view'] as String?;
            if (ref.mounted && saved != null && saved.isNotEmpty) {
              state = saved;
            }
          } catch (_) {
            // Non-critical: fall back to default view.
          }
        }),
      );
    }
    return 'timeline';
  }

  Future<void> setPreferredView(String viewId) async {
    state = viewId;
    final userId = ref.read(currentAuthUserProvider)?.id;
    if (userId == null || !ref.read(isSupabaseConfiguredProvider)) return;
    try {
      await ref
          .read(supabaseClientProvider)
          .from('profiles')
          .update({'preferred_day_view': viewId})
          .eq('id', userId);
    } catch (_) {
      // Preference already updated in memory; ignore transient save errors.
    }
  }
}

final preferredDayViewProvider =
    NotifierProvider<PreferredDayViewNotifier, String>(
      PreferredDayViewNotifier.new,
    );

/// Resolves the active [DayView] widget implementation for the user's setting.
final activeDayViewProvider = Provider<DayView>((ref) {
  final views = ref.watch(dayViewsProvider);
  final preferredId = ref.watch(preferredDayViewProvider);
  return views.firstWhere(
    (v) => v.id == preferredId,
    orElse: () => views.first,
  );
});

/// Cards for [selectedDateProvider], kept in sync with Supabase.
class DailyCardsController extends AsyncNotifier<List<DayCard>> {
  int _lastSelfRevision = -1;

  void _notifyCardsChanged() {
    ref.read(cardsRevisionProvider.notifier).bump();
    _lastSelfRevision = ref.read(cardsRevisionProvider);
  }

  @override
  Future<List<DayCard>> build() async {
    final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
    if (userId == null) return const [];
    final date = ref.watch(selectedDateProvider);

    // Reload if another feature (e.g. Prayer card generator) mutated cards.
    ref.listen<int>(cardsRevisionProvider, (_, next) {
      if (next != _lastSelfRevision) {
        ref.invalidateSelf();
      }
    });

    final cardRepo = ref.watch(dailyCardRepositoryProvider);
    final existing = await cardRepo.fetchCardsForDate(date);

    // Auto-add recurring daily templates when loading Today (at most once per
    // template per calendar date, never mutating past/future days).
    if (date == dateOnly(DateTime.now())) {
      return _applyDueAutoTemplates(
        userId: userId,
        today: date,
        existing: existing,
        cardRepo: cardRepo,
      );
    }
    return existing;
  }

  Future<List<DayCard>> _applyDueAutoTemplates({
    required String userId,
    required DateTime today,
    required List<DayCard> existing,
    required DailyCardRepository cardRepo,
  }) async {
    final store = ref.read(autoTemplatesStoreProvider);
    final autoIds = await store.getAutoTemplateIds(userId);
    if (autoIds.isEmpty) return existing;

    final sqlDate = formatSqlDate(today);
    final appliedIds = await store.getAppliedForDate(userId, sqlDate);
    final pendingIds = autoIds.difference(appliedIds);
    if (pendingIds.isEmpty) return existing;

    try {
      final templates = await ref
          .read(cardTemplateRepositoryProvider)
          .fetchTemplates();
      final dueTemplates = [
        for (final t in templates)
          if (pendingIds.contains(t.id)) t,
      ];
      if (dueTemplates.isEmpty) return existing;

      final existingTemplateIds = {
        for (final c in existing)
          if (c.templateId != null) c.templateId!,
      };
      final toInsert = [
        for (final t in dueTemplates)
          if (!existingTemplateIds.contains(t.id)) t,
      ];

      final created = toInsert.isEmpty
          ? const <DayCard>[]
          : await AddCardsFromTemplates(cardRepo)(toInsert, targetDate: today);
      await store.markAppliedForDate(
        userId,
        sqlDate,
        dueTemplates.map((t) => t.id),
      );
      if (created.isNotEmpty) {
        if (ref.mounted) _notifyCardsChanged();
        return sortCardsChronologically([...existing, ...created]);
      }
    } catch (_) {
      // Never block Today from rendering if auto-template expansion hits a
      // transient error; it will retry cleanly on the next refresh.
    }
    return existing;
  }

  Future<void> refresh() async {
    final date = ref.read(selectedDateProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(dailyCardRepositoryProvider).fetchCardsForDate(date),
    );
  }

  Future<String> _resolveTagId(String rawTagId) async {
    if (rawTagId.trim().isNotEmpty) return rawTagId;
    final untaggedId = await ref
        .read(dailyCardRepositoryProvider)
        .ensureUntaggedTagId();
    if (ref.mounted) ref.invalidate(tagCatalogProvider);
    return untaggedId;
  }

  Future<DayCard> createCard(CardDraft draft) async {
    try {
      final resolvedTagId = await _resolveTagId(draft.tagId);
      final created = await CreateCard(ref.read(dailyCardRepositoryProvider))(
        CardDraft(
          tagId: resolvedTagId,
          templateId: draft.templateId,
          cardDate: draft.cardDate,
          title: draft.title,
          startTime: draft.startTime,
          endTime: draft.endTime,
          status: draft.status,
          note: draft.note,
        ),
      );
      final currentDate = ref.read(selectedDateProvider);
      if (dateOnly(created.cardDate) == currentDate) {
        final existing = state.value ?? const <DayCard>[];
        state = AsyncData(sortCardsChronologically([...existing, created]));
      }
      _notifyCardsChanged();
      return created;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<DayCard> updateCard(DayCard card) async {
    try {
      final resolvedTagId = await _resolveTagId(card.tagId);
      final updated = await UpdateCard(ref.read(dailyCardRepositoryProvider))(
        card.copyWith(tagId: resolvedTagId),
      );
      final existing = state.value ?? const <DayCard>[];
      final currentDate = ref.read(selectedDateProvider);
      final next = [
        for (final c in existing)
          if (c.id != updated.id)
            c
          else if (dateOnly(updated.cardDate) == currentDate)
            updated,
      ];
      state = AsyncData(sortCardsChronologically(next));
      _notifyCardsChanged();
      return updated;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<void> setStatus(String cardId, CardStatus status) async {
    final existing = state.value ?? const <DayCard>[];
    try {
      final updated = await ref
          .read(dailyCardRepositoryProvider)
          .updateStatus(cardId, status);
      state = AsyncData(
        sortCardsChronologically([
          for (final c in existing) c.id == updated.id ? updated : c,
        ]),
      );
      _notifyCardsChanged();
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<DayCard> duplicateCard(DayCard card) async {
    final existing = state.value ?? const <DayCard>[];
    try {
      final copy = await DuplicateCard(ref.read(dailyCardRepositoryProvider))(
        card,
      );
      state = AsyncData(sortCardsChronologically([...existing, copy]));
      _notifyCardsChanged();
      return copy;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<int> copyCardsToSelectedDate(List<DayCard> cards) async {
    final existing = state.value ?? const <DayCard>[];
    final targetDate = ref.read(selectedDateProvider);
    try {
      final created = await CopyCardsToDate(
        ref.read(dailyCardRepositoryProvider),
      )(cards, targetDate: targetDate);
      if (created.isNotEmpty) {
        state = AsyncData(sortCardsChronologically([...existing, ...created]));
        _notifyCardsChanged();
      }
      return created.length;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<int> copyPreviousDayPlan() async {
    final existing = state.value ?? const <DayCard>[];
    final targetDate = ref.read(selectedDateProvider);
    try {
      final created = await CopyPreviousDayPlan(
        ref.read(dailyCardRepositoryProvider),
      )(targetDate);
      if (created.isNotEmpty) {
        state = AsyncData(sortCardsChronologically([...existing, ...created]));
        _notifyCardsChanged();
      }
      return created.length;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<int> addFromTemplates(List<CardTemplate> templates) async {
    final existing = state.value ?? const <DayCard>[];
    final targetDate = ref.read(selectedDateProvider);
    try {
      final created = await AddCardsFromTemplates(
        ref.read(dailyCardRepositoryProvider),
      )(templates, targetDate: targetDate);
      if (created.isNotEmpty) {
        state = AsyncData(sortCardsChronologically([...existing, ...created]));
        _notifyCardsChanged();
      }
      return created.length;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<void> deleteCard(String cardId) async {
    final existing = state.value ?? const <DayCard>[];
    try {
      await ref.read(dailyCardRepositoryProvider).deleteCard(cardId);
      state = AsyncData([
        for (final c in existing)
          if (c.id != cardId) c,
      ]);
      _notifyCardsChanged();
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}

final dailyCardsControllerProvider =
    AsyncNotifierProvider<DailyCardsController, List<DayCard>>(
      DailyCardsController.new,
    );

/// User's reusable card templates (`muhasaba.card_templates`).
class CardTemplatesController extends AsyncNotifier<List<CardTemplate>> {
  @override
  Future<List<CardTemplate>> build() async {
    final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
    if (userId == null) return const [];
    return ref.watch(cardTemplateRepositoryProvider).fetchTemplates();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(cardTemplateRepositoryProvider).fetchTemplates(),
    );
  }

  Future<String> _resolveTagId(String rawTagId) async {
    if (rawTagId.trim().isNotEmpty) return rawTagId;
    final untaggedId = await ref
        .read(dailyCardRepositoryProvider)
        .ensureUntaggedTagId();
    if (ref.mounted) ref.invalidate(tagCatalogProvider);
    return untaggedId;
  }

  Future<CardTemplate> createTemplate(CardTemplateDraft draft) async {
    final existing = state.value ?? const <CardTemplate>[];
    try {
      final resolvedTagId = await _resolveTagId(draft.tagId);
      final created =
          await CreateCardTemplate(ref.read(cardTemplateRepositoryProvider))(
            CardTemplateDraft(
              tagId: resolvedTagId,
              title: draft.title,
              defaultStart: draft.defaultStart,
              defaultEnd: draft.defaultEnd,
            ),
          );
      state = AsyncData([...existing, created]);
      return created;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<CardTemplate> updateTemplate(CardTemplate template) async {
    final existing = state.value ?? const <CardTemplate>[];
    try {
      final resolvedTagId = await _resolveTagId(template.tagId);
      final updated = await UpdateCardTemplate(
        ref.read(cardTemplateRepositoryProvider),
      )(template.copyWith(tagId: resolvedTagId));
      state = AsyncData([
        for (final t in existing) t.id == updated.id ? updated : t,
      ]);
      return updated;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<void> deleteTemplate(String id) async {
    final existing = state.value ?? const <CardTemplate>[];
    try {
      await ref.read(cardTemplateRepositoryProvider).deleteTemplate(id);
      state = AsyncData([
        for (final t in existing)
          if (t.id != id) t,
      ]);
      unawaited(ref.read(autoTemplateIdsProvider.notifier).remove(id));
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}

final cardTemplatesControllerProvider =
    AsyncNotifierProvider<CardTemplatesController, List<CardTemplate>>(
      CardTemplatesController.new,
    );

/// Set of template IDs configured to auto-add every morning on Today.
class AutoTemplateIdsController extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
    if (userId == null) return const {};
    return ref.watch(autoTemplatesStoreProvider).getAutoTemplateIds(userId);
  }

  Future<void> setEnabled(String templateId, {required bool enabled}) async {
    final userId = ref.read(currentAuthUserProvider)?.id;
    if (userId == null) return;
    final updated = await ref
        .read(autoTemplatesStoreProvider)
        .setAutoTemplate(userId, templateId, enabled: enabled);
    state = AsyncData(updated);
    if (enabled && ref.read(selectedDateProvider) == dateOnly(DateTime.now())) {
      ref.invalidate(dailyCardsControllerProvider);
    }
  }

  Future<void> remove(String templateId) async {
    final userId = ref.read(currentAuthUserProvider)?.id;
    if (userId == null) return;
    await ref
        .read(autoTemplatesStoreProvider)
        .removeTemplate(userId, templateId);
    final current = state.value;
    if (current != null && current.contains(templateId)) {
      state = AsyncData({...current}..remove(templateId));
    }
  }
}

final autoTemplateIdsProvider =
    AsyncNotifierProvider<AutoTemplateIdsController, Set<String>>(
      AutoTemplateIdsController.new,
    );
