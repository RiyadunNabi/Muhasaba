import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/shared/data/default_tags_seeder.dart';
import 'package:life_tracker/shared/domain/default_tags.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Tag _tagFromRow(Map<String, dynamic> map) => Tag(
  id: map['id'] as String,
  parentId: map['parent_id'] as String?,
  name: map['name'] as String,
  color: map['color'] as String?,
  icon: map['icon'] as String?,
  isArchived: (map['is_archived'] as bool?) ?? false,
  updatedAt: map['updated_at'] != null
      ? DateTime.parse(map['updated_at'] as String)
      : null,
);

Future<List<Tag>> _fetchAllTags(SupabaseClient client) async {
  final rows = await client
      .from('tags')
      .select()
      .order('name', ascending: true);
  return [for (final map in rows) _tagFromRow(map)];
}

Future<void> _insertMissingDefaultTags(
  SupabaseClient client,
  List<Tag> existing,
) async {
  final missing = DefaultTagsCatalog.missingFrom(existing);
  if (missing.isEmpty) return;

  final rootRows = await client
      .from('tags')
      .insert([
        for (final preset in missing)
          {'name': preset.name, 'color': preset.color, 'icon': preset.icon},
      ])
      .select('id, name');

  final idByName = {
    for (final row in rootRows)
      (row['name'] as String).toLowerCase(): row['id'] as String,
  };

  final childPayload = <Map<String, dynamic>>[];
  for (final preset in missing) {
    final parentId = idByName[preset.name.toLowerCase()];
    if (parentId == null) continue;
    for (final sub in preset.subTags) {
      childPayload.add({
        'parent_id': parentId,
        'name': sub.name,
        'color': sub.color,
        'icon': sub.icon,
      });
    }
  }
  if (childPayload.isNotEmpty) {
    await client.from('tags').insert(childPayload);
  }
}

/// Read-only list of all user tags (including archived ones so historical cards
/// still display their tag name, color and ancestor path).
///
/// Automatically seeds any missing frequently used default tags once per user
/// on first load so default tags are immediately ready across Today and Tags.
///
/// Features like `daily_tracker`, `prayer` and `stats` watch this provider
/// without importing `features/tags/`. `features/tags/` invalidates it whenever
/// tags change.
final tagCatalogProvider = FutureProvider<List<Tag>>((ref) async {
  final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
  if (userId == null) return const [];

  final client = ref.watch(supabaseClientProvider);
  final seedStore = ref.watch(defaultTagSeedStoreProvider);
  try {
    final existing = await _fetchAllTags(client);
    final seeded = await DefaultTagsSeedCoordinator.runOncePerUser(
      userId: userId,
      store: seedStore,
      seed: () => _insertMissingDefaultTags(client, existing),
    );
    if (seeded) {
      return await _fetchAllTags(client);
    }
    return existing;
  } catch (e) {
    throw mapErrorToFailure(e);
  }
});
