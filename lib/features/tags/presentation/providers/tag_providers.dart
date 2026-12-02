import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/tags/data/supabase_tag_repository.dart';
import 'package:life_tracker/features/tags/domain/tag_repository.dart';
import 'package:life_tracker/features/tags/domain/tag_tree.dart';
import 'package:life_tracker/features/tags/domain/tag_use_cases.dart';
import 'package:life_tracker/shared/data/default_tags_seeder.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/default_tags.dart';
import 'package:life_tracker/shared/domain/tag.dart';

/// Active [TagRepository]. Override in tests with `FakeTagRepository`.
final tagRepositoryProvider = Provider<TagRepository>((ref) {
  return SupabaseTagRepository(ref.watch(supabaseClientProvider));
});

/// Whether archived tags are shown on the Tags screen.
class ShowArchivedTagsNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

final showArchivedTagsProvider =
    NotifierProvider<ShowArchivedTagsNotifier, bool>(
      ShowArchivedTagsNotifier.new,
    );

/// Holds all tags for the signed-in user (active + archived) and exposes CRUD
/// mutations backed by domain use cases.
class TagsController extends AsyncNotifier<List<Tag>> {
  @override
  Future<List<Tag>> build() async {
    // Re-fetch automatically when the signed-in user changes.
    final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
    if (userId == null) return const [];
    final repo = ref.watch(tagRepositoryProvider);
    final seedStore = ref.watch(defaultTagSeedStoreProvider);

    final existing = await repo.fetchTags(includeArchived: true);
    final seeded = await DefaultTagsSeedCoordinator.runOncePerUser(
      userId: userId,
      store: seedStore,
      seed: () => AddDefaultTagPresets(repo)(
        DefaultTagsCatalog.presets,
        existing: existing,
      ),
    );
    if (seeded) {
      if (ref.mounted) ref.invalidate(tagCatalogProvider);
      return repo.fetchTags(includeArchived: true);
    }
    return existing;
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(tagRepositoryProvider).fetchTags(includeArchived: true),
    );
  }

  Future<Tag> createTag(TagDraft draft) async {
    final existing = state.value ?? const <Tag>[];
    try {
      final created = await CreateTag(ref.read(tagRepositoryProvider))(
        draft,
        existing: existing,
      );
      state = AsyncData([...existing, created]);
      ref.invalidate(tagCatalogProvider);
      return created;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<Tag> updateTag(Tag tag) async {
    final existing = state.value ?? const <Tag>[];
    try {
      final updated = await UpdateTag(ref.read(tagRepositoryProvider))(
        tag,
        existing: existing,
      );
      state = AsyncData([
        for (final t in existing) t.id == updated.id ? updated : t,
      ]);
      ref.invalidate(tagCatalogProvider);
      return updated;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<void> setArchived(String tagId, {required bool archived}) async {
    final existing = state.value ?? const <Tag>[];
    try {
      await SetTagArchived(ref.read(tagRepositoryProvider))(
        tagId,
        archived: archived,
        existing: existing,
      );
      final tree = TagTree(existing);
      final affected = archived
          ? {tagId, ...tree.descendantIdsOf(tagId)}
          : {for (final t in tree.pathTo(tagId)) t.id};
      state = AsyncData([
        for (final t in existing)
          affected.contains(t.id) ? t.copyWith(isArchived: archived) : t,
      ]);
      ref.invalidate(tagCatalogProvider);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<void> deleteTag(String tagId) async {
    final existing = state.value ?? const <Tag>[];
    try {
      await DeleteTag(ref.read(tagRepositoryProvider))(tagId);
      final tree = TagTree(existing);
      final removed = {tagId, ...tree.descendantIdsOf(tagId)};
      state = AsyncData([
        for (final t in existing)
          if (!removed.contains(t.id)) t,
      ]);
      ref.invalidate(tagCatalogProvider);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  Future<List<Tag>> addDefaultPresets(List<DefaultTagPreset> presets) async {
    final existing = state.value ?? const <Tag>[];
    try {
      final created = await AddDefaultTagPresets(
        ref.read(tagRepositoryProvider),
      )(presets, existing: existing);
      if (created.isNotEmpty) {
        state = AsyncData([...existing, ...created]);
        ref.invalidate(tagCatalogProvider);
      }
      return created;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}

final tagsControllerProvider = AsyncNotifierProvider<TagsController, List<Tag>>(
  TagsController.new,
);
