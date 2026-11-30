import 'package:life_tracker/features/prayer/domain/prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';

/// v1 [PrayerTimeProvider] implementation that reads the user's manually
/// configured prayer times from `muhasaba.prayer_settings`.
///
/// A future `AutoPrayerTimeProvider` (using latitude, longitude and
/// calculation method) can replace this without touching callers.
class ManualPrayerTimeProvider implements PrayerTimeProvider {
  const ManualPrayerTimeProvider(this._repo);

  final PrayerRepository _repo;

  @override
  Future<DailyPrayerTimes> getPrayerTimes(DateTime date) async {
    final settings = await _repo.fetchSettings();
    return DailyPrayerTimes(
      date: DateTime(date.year, date.month, date.day),
      times: settings.times,
      defaultDurationMinutes: settings.defaultDurationMin,
    );
  }
}
