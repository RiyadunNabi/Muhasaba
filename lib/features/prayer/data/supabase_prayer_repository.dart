import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/prayer/domain/prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase-backed [PrayerRepository] targeting `muhasaba.prayer_settings`,
/// `muhasaba.tags` and `muhasaba.cards`.
class SupabasePrayerRepository implements PrayerRepository {
  const SupabasePrayerRepository(this._client);

  final SupabaseClient _client;

  static String _sqlDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  Future<PrayerSettings> fetchSettings() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const AuthFailure('Not signed in.');

    try {
      final row = await _client
          .from('prayer_settings')
          .select()
          .eq('user_id', userId)
          .maybeSingle();
      if (row == null) return PrayerSettings.defaults();
      return _settingsFromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<PrayerSettings> saveSettings(PrayerSettings settings) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw const AuthFailure('Not signed in.');

    try {
      final row = await _client
          .from('prayer_settings')
          .upsert({
            'user_id': userId,
            'mode': settings.mode,
            'fajr_time': settings.times[PrayerName.fajr]?.toSqlString(),
            'dhuhr_time': settings.times[PrayerName.dhuhr]?.toSqlString(),
            'asr_time': settings.times[PrayerName.asr]?.toSqlString(),
            'maghrib_time': settings.times[PrayerName.maghrib]?.toSqlString(),
            'isha_time': settings.times[PrayerName.isha]?.toSqlString(),
            'default_duration_min': settings.defaultDurationMin,
            'latitude': settings.latitude,
            'longitude': settings.longitude,
            'calc_method': settings.calcMethod,
          }, onConflict: 'user_id')
          .select()
          .single();
      return _settingsFromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<Map<PrayerName, String>> ensurePrayerTags() async {
    try {
      final rows = await _client
          .from('tags')
          .select('id, parent_id, name, icon, is_archived')
          .order('name');

      // Find or create top-level "Prayer" tag.
      String? rootId;
      for (final row in rows) {
        if (row['parent_id'] == null &&
            (row['name'] as String).trim().toLowerCase() == 'prayer') {
          rootId = row['id'] as String;
          final needsUnarchive = row['is_archived'] == true;
          final needsIcon = row['icon'] != 'mosque';
          if (needsUnarchive || needsIcon) {
            await _client
                .from('tags')
                .update({
                  if (needsUnarchive) 'is_archived': false,
                  if (needsIcon) 'icon': 'mosque',
                })
                .eq('id', rootId);
          }
          break;
        }
      }

      if (rootId == null) {
        final created = await _client
            .from('tags')
            .insert({'name': 'Prayer', 'color': '#10B981', 'icon': 'mosque'})
            .select('id')
            .single();
        rootId = created['id'] as String;
      }

      // Find or create the 5 sub-tags under Prayer.
      final existingChildren = <String, String>{};
      final archivedChildren = <String>{};
      final childrenMissingIcon = <String>{};
      for (final row in rows) {
        if (row['parent_id'] == rootId) {
          final key = (row['name'] as String).trim().toLowerCase();
          final id = row['id'] as String;
          existingChildren[key] = id;
          if (row['is_archived'] == true) archivedChildren.add(id);
          if (row['icon'] != 'mosque') childrenMissingIcon.add(id);
        }
      }

      final result = <PrayerName, String>{};
      for (final prayer in PrayerName.values) {
        final existingId = existingChildren[prayer.name];
        if (existingId != null) {
          final needsUnarchive = archivedChildren.contains(existingId);
          final needsIcon = childrenMissingIcon.contains(existingId);
          if (needsUnarchive || needsIcon) {
            await _client
                .from('tags')
                .update({
                  if (needsUnarchive) 'is_archived': false,
                  if (needsIcon) 'icon': 'mosque',
                })
                .eq('id', existingId);
          }
          result[prayer] = existingId;
        } else {
          final inserted = await _client
              .from('tags')
              .insert({
                'parent_id': rootId,
                'name': prayer.displayName,
                'color': '#10B981',
                'icon': 'mosque',
              })
              .select('id')
              .single();
          result[prayer] = inserted['id'] as String;
        }
      }

      return result;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<List<DayCard>> fetchPrayerCardsInRange({
    required DateTime startDate,
    required DateTime endDate,
    required Set<String> prayerTagIds,
  }) async {
    if (prayerTagIds.isEmpty) return const [];
    try {
      final rows = await _client
          .from('cards')
          .select()
          .inFilter('tag_id', prayerTagIds.toList(growable: false))
          .gte('card_date', _sqlDate(startDate))
          .lte('card_date', _sqlDate(endDate))
          .order('card_date', ascending: true);
      return [for (final row in rows) _cardFromMap(row)];
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<int> insertPrayerCards(List<PrayerCardDraft> drafts) async {
    if (drafts.isEmpty) return 0;
    try {
      final rows = await _client
          .from('cards')
          .insert([
            for (final d in drafts)
              {
                'tag_id': d.tagId,
                'card_date': _sqlDate(d.cardDate),
                'title': d.title,
                'start_time': d.startTime.toSqlString(),
                'end_time': d.endTime.toSqlString(),
                'status': 'pending',
                if (d.note != null) 'note': d.note,
              },
          ])
          .select('id');
      return rows.length;
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  static PrayerSettings _settingsFromMap(Map<String, dynamic> row) {
    final defaults = PrayerSettings.defaults().times;
    ClockTime readTime(String key, PrayerName p) =>
        ClockTime.tryParseSql(row[key] as String?) ?? defaults[p]!;

    return PrayerSettings(
      mode: (row['mode'] as String?) ?? 'manual',
      times: {
        PrayerName.fajr: readTime('fajr_time', PrayerName.fajr),
        PrayerName.dhuhr: readTime('dhuhr_time', PrayerName.dhuhr),
        PrayerName.asr: readTime('asr_time', PrayerName.asr),
        PrayerName.maghrib: readTime('maghrib_time', PrayerName.maghrib),
        PrayerName.isha: readTime('isha_time', PrayerName.isha),
      },
      defaultDurationMin: (row['default_duration_min'] as int?) ?? 20,
      latitude: (row['latitude'] as num?)?.toDouble(),
      longitude: (row['longitude'] as num?)?.toDouble(),
      calcMethod: row['calc_method'] as String?,
      updatedAt: row['updated_at'] != null
          ? DateTime.parse(row['updated_at'] as String)
          : null,
    );
  }

  static DayCard _cardFromMap(Map<String, dynamic> map) {
    final parsed = DateTime.parse(map['card_date'] as String);
    return DayCard(
      id: map['id'] as String,
      tagId: map['tag_id'] as String,
      templateId: map['template_id'] as String?,
      cardDate: DateTime(parsed.year, parsed.month, parsed.day),
      title: map['title'] as String,
      startTime: ClockTime.tryParseSql(map['start_time'] as String?),
      endTime: ClockTime.tryParseSql(map['end_time'] as String?),
      status: CardStatus.fromWire((map['status'] as String?) ?? 'pending'),
      note: map['note'] as String?,
      completedAt: map['completed_at'] != null
          ? DateTime.parse(map['completed_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }
}
