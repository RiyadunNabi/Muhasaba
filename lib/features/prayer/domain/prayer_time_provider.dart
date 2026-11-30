import 'package:life_tracker/shared/domain/day_card.dart';

/// The five daily obligatory prayers.
enum PrayerName {
  fajr('Fajr'),
  dhuhr('Dhuhr'),
  asr('Asr'),
  maghrib('Maghrib'),
  isha('Isha');

  const PrayerName(this.displayName);
  final String displayName;
}

/// Start times for the five daily prayers on a specific calendar date.
class DailyPrayerTimes {
  const DailyPrayerTimes({
    required this.date,
    required this.times,
    this.defaultDurationMinutes = 20,
  });

  final DateTime date;
  final Map<PrayerName, ClockTime> times;
  final int defaultDurationMinutes;
}

/// Strategy interface for obtaining prayer times (spec §4.3 & §11.3).
///
/// v1 uses `ManualPrayerTimeProvider` (reads `muhasaba.prayer_settings`).
/// A future `AutoPrayerTimeProvider` (location + calculation method) plugs in
/// behind this interface without touching callers.
abstract interface class PrayerTimeProvider {
  Future<DailyPrayerTimes> getPrayerTimes(DateTime date);
}
