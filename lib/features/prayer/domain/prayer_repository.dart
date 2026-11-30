import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// Input used when generating prayer cards directly into `muhasaba.cards`.
class PrayerCardDraft {
  const PrayerCardDraft({
    required this.tagId,
    required this.cardDate,
    required this.title,
    required this.startTime,
    required this.endTime,
    this.note,
  });

  final String tagId;
  final DateTime cardDate;
  final String title;
  final ClockTime startTime;
  final ClockTime endTime;
  final String? note;
}

/// Contract for prayer settings, prayer tag bootstrapping, and prayer card
/// reads/writes.
abstract interface class PrayerRepository {
  Future<PrayerSettings> fetchSettings();

  Future<PrayerSettings> saveSettings(PrayerSettings settings);

  /// Finds (or creates if missing) the top-level `Prayer` tag and its 5
  /// sub-tags (`Fajr`, `Dhuhr`, `Asr`, `Maghrib`, `Isha`).
  Future<Map<PrayerName, String>> ensurePrayerTags();

  /// Fetches all cards tagged under any of [prayerTagIds] within
  /// `[startDate, endDate]` inclusive.
  Future<List<DayCard>> fetchPrayerCardsInRange({
    required DateTime startDate,
    required DateTime endDate,
    required Set<String> prayerTagIds,
  });

  Future<int> insertPrayerCards(List<PrayerCardDraft> drafts);
}
