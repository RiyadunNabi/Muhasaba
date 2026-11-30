import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/shared/domain/tag.dart';

/// Read-only list of all user tags (including archived ones so historical cards
/// still display their tag name, color and ancestor path).
///
/// Features like `daily_tracker`, `prayer` and `stats` watch this provider
/// without importing `features/tags/`. `features/tags/` invalidates it whenever
/// tags change.
final tagCatalogProvider = FutureProvider<List<Tag>>((ref) async {
  final userId = ref.watch(currentAuthUserProvider.select((u) => u?.id));
  if (userId == null) return const [];

  final client = ref.watch(supabaseClientProvider);
  try {
    final rows = await client
        .from('tags')
        .select()
        .order('name', ascending: true);
    return [
      for (final map in rows)
        Tag(
          id: map['id'] as String,
          parentId: map['parent_id'] as String?,
          name: map['name'] as String,
          color: map['color'] as String?,
          icon: map['icon'] as String?,
          isArchived: (map['is_archived'] as bool?) ?? false,
          updatedAt: map['updated_at'] != null
              ? DateTime.parse(map['updated_at'] as String)
              : null,
        ),
    ];
  } catch (e) {
    throw mapErrorToFailure(e);
  }
});
