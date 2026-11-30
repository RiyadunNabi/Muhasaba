import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/stats/domain/stats_repository.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed [StatsRepository] reading `muhasaba.cards`.
class SupabaseStatsRepository implements StatsRepository {
  const SupabaseStatsRepository(this._client);

  final SupabaseClient _client;

  static String _sqlDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  Future<List<DayCard>> fetchCardsInRange({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      final rows = await _client
          .from('cards')
          .select()
          .gte('card_date', _sqlDate(startDate))
          .lte('card_date', _sqlDate(endDate))
          .order('card_date', ascending: true);
      return [
        for (final map in rows)
          () {
            final parsed = DateTime.parse(map['card_date'] as String);
            return DayCard(
              id: map['id'] as String,
              tagId: map['tag_id'] as String,
              templateId: map['template_id'] as String?,
              cardDate: DateTime(parsed.year, parsed.month, parsed.day),
              title: map['title'] as String,
              startTime: ClockTime.tryParseSql(map['start_time'] as String?),
              endTime: ClockTime.tryParseSql(map['end_time'] as String?),
              status: CardStatus.fromWire(
                (map['status'] as String?) ?? 'pending',
              ),
              note: map['note'] as String?,
              completedAt: map['completed_at'] != null
                  ? DateTime.parse(map['completed_at'] as String)
                  : null,
              updatedAt: map['updated_at'] != null
                  ? DateTime.parse(map['updated_at'] as String)
                  : null,
            );
          }(),
      ];
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }
}
