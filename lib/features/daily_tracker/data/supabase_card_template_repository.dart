import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/daily_tracker/data/card_template_dto.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed [CardTemplateRepository] targeting `muhasaba.card_templates`.
class SupabaseCardTemplateRepository implements CardTemplateRepository {
  const SupabaseCardTemplateRepository(this._client);

  final SupabaseClient _client;
  static const _table = 'card_templates';

  @override
  Future<List<CardTemplate>> fetchTemplates() async {
    try {
      final rows = await _client
          .from(_table)
          .select()
          .order('default_start', ascending: true, nullsFirst: false)
          .order('title', ascending: true);
      return [for (final row in rows) CardTemplateDto.fromMap(row)];
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<CardTemplate> createTemplate(CardTemplateDraft draft) async {
    try {
      final row = await _client
          .from(_table)
          .insert(CardTemplateDto.toInsertMap(draft))
          .select()
          .single();
      return CardTemplateDto.fromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<CardTemplate> updateTemplate(CardTemplate template) async {
    try {
      final row = await _client
          .from(_table)
          .update(CardTemplateDto.toUpdateMap(template))
          .eq('id', template.id)
          .select()
          .single();
      return CardTemplateDto.fromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<void> deleteTemplate(String id) async {
    try {
      await _client.from(_table).delete().eq('id', id);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}
