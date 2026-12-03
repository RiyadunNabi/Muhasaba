import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/daily_tracker/data/day_card_dto.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_card_repository.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed [DailyCardRepository] targeting `muhasaba.cards`.
class SupabaseDailyCardRepository implements DailyCardRepository {
  const SupabaseDailyCardRepository(this._client);

  final SupabaseClient _client;
  static const _table = 'cards';

  @override
  Future<List<DayCard>> fetchCardsForDate(DateTime date) async {
    try {
      final rows = await _client
          .from(_table)
          .select()
          .eq('card_date', formatSqlDate(date))
          .order('start_time', ascending: true, nullsFirst: false)
          .order('title', ascending: true);
      return sortCardsChronologically([
        for (final row in rows) DayCardDto.fromMap(row),
      ]);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<DayCard> createCard(CardDraft draft) async {
    try {
      final row = await _client
          .from(_table)
          .insert(DayCardDto.toInsertMap(draft))
          .select()
          .single();
      return DayCardDto.fromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<List<DayCard>> createCards(List<CardDraft> drafts) async {
    if (drafts.isEmpty) return const [];
    try {
      final rows = await _client.from(_table).insert([
        for (final d in drafts) DayCardDto.toInsertMap(d),
      ]).select();
      return [for (final row in rows) DayCardDto.fromMap(row)];
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<DayCard> updateCard(DayCard card) async {
    try {
      final row = await _client
          .from(_table)
          .update(DayCardDto.toUpdateMap(card))
          .eq('id', card.id)
          .select()
          .single();
      return DayCardDto.fromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<DayCard> updateStatus(String id, CardStatus status) async {
    try {
      final row = await _client
          .from(_table)
          .update({'status': status.name})
          .eq('id', id)
          .select()
          .single();
      return DayCardDto.fromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<void> deleteCard(String id) async {
    try {
      await _client.from(_table).delete().eq('id', id);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<String> ensureUntaggedTagId() async {
    try {
      final rows = await _client
          .from('tags')
          .select('id, name, parent_id, is_archived')
          .isFilter('parent_id', null);
      for (final row in rows) {
        if ((row['name'] as String).trim().toLowerCase() == 'untagged') {
          final id = row['id'] as String;
          if (row['is_archived'] == true) {
            await _client
                .from('tags')
                .update({'is_archived': false})
                .eq('id', id);
          }
          return id;
        }
      }
      final created = await _client
          .from('tags')
          .insert({
            'name': Tag.untaggedName,
            'color': '#64748B',
            'icon': 'label',
          })
          .select('id')
          .single();
      return created['id'] as String;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}
