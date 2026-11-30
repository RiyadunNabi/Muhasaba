import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/prayer/domain/prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_calculator.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';

/// [PrayerTimeProvider] implementation that calculates prayer times
/// automatically from the user's saved coordinates and calculation method
/// (`muhasaba.prayer_settings`).
class AutoPrayerTimeProvider implements PrayerTimeProvider {
  const AutoPrayerTimeProvider(this._repo, {this.timezoneOffsetHours});

  final PrayerRepository _repo;
  final double? timezoneOffsetHours;

  @override
  Future<DailyPrayerTimes> getPrayerTimes(DateTime date) async {
    final settings = await _repo.fetchSettings();
    return fromSettings(
      settings,
      date: date,
      timezoneOffsetHours: timezoneOffsetHours,
    );
  }

  /// Synchronous calculation helper used both by [getPrayerTimes] and the
  /// Settings live preview.
  static DailyPrayerTimes fromSettings(
    PrayerSettings settings, {
    required DateTime date,
    double? timezoneOffsetHours,
  }) {
    final lat = settings.latitude;
    final lng = settings.longitude;
    if (lat == null || lng == null) {
      throw const ValidationFailure(
        'Set your location in Prayer times settings to use Auto mode.',
      );
    }
    final config = PrayerCalcConfig.parse(settings.calcMethod);
    final calculated = PrayerTimeCalculator.calculateSchedule(
      date: date,
      latitude: lat,
      longitude: lng,
      config: config,
      timezoneOffsetHours: timezoneOffsetHours,
    );
    return DailyPrayerTimes(
      date: DateTime(date.year, date.month, date.day),
      times: calculated.times,
      windows: calculated.windows,
      sunrise: calculated.sunrise,
      defaultDurationMinutes: settings.defaultDurationMin,
    );
  }
}

/// Delegates to either [AutoPrayerTimeProvider] or manual times depending on
/// `prayer_settings.mode` (`'auto'` vs `'manual'`).
///
/// Callers depend only on [PrayerTimeProvider] and never need to know which
/// mode is active (spec §4.3 & §11.3).
class ConfigurablePrayerTimeProvider implements PrayerTimeProvider {
  const ConfigurablePrayerTimeProvider(this._repo, {this.timezoneOffsetHours});

  final PrayerRepository _repo;
  final double? timezoneOffsetHours;

  @override
  Future<DailyPrayerTimes> getPrayerTimes(DateTime date) async {
    final settings = await _repo.fetchSettings();
    if (settings.mode == 'auto' &&
        settings.latitude != null &&
        settings.longitude != null) {
      return AutoPrayerTimeProvider.fromSettings(
        settings,
        date: date,
        timezoneOffsetHours: timezoneOffsetHours,
      );
    }
    return DailyPrayerTimes(
      date: DateTime(date.year, date.month, date.day),
      times: settings.times,
      defaultDurationMinutes: settings.defaultDurationMin,
    );
  }
}
