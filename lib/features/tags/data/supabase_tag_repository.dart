import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/tags/data/tag_dto.dart';
import 'package:life_tracker/features/tags/domain/tag_repository.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed [TagRepository] targeting `muhasaba.tags`.
class SupabaseTagRepository implements TagRepository {
  const SupabaseTagRepository(this._client);

  final SupabaseClient _client;
  static const _table = 'tags';

  @override
  Future<List<Tag>> fetchTags({bool includeArchived = false}) async {
    try {
      final base = _client.from(_table).select();
      final filtered = includeArchived ? base : base.eq('is_archived', false);
      final rows = await filtered.order('name', ascending: true);
      return [for (final row in rows) TagDto.fromMap(row)];
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<Tag> createTag(TagDraft draft) async {
    try {
      final row = await _client
          .from(_table)
          .insert(TagDto.toInsertMap(draft))
          .select()
          .single();
      return TagDto.fromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<Tag> updateTag(Tag tag) async {
    try {
      final row = await _client
          .from(_table)
          .update(TagDto.toUpdateMap(tag))
          .eq('id', tag.id)
          .select()
          .single();
      return TagDto.fromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<void> setArchived(
    Iterable<String> ids, {
    required bool archived,
  }) async {
    final idList = ids.toList(growable: false);
    if (idList.isEmpty) return;
    try {
      await _client
          .from(_table)
          .update({'is_archived': archived})
          .inFilter('id', idList);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<void> deleteTag(String id) async {
    try {
      await _client.from(_table).delete().eq('id', id);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}
