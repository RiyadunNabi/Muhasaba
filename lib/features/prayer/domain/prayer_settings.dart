import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// User's prayer time configuration stored in `muhasaba.prayer_settings`.
class PrayerSettings {
  const PrayerSettings({
    this.mode = 'manual',
    required this.times,
    this.defaultDurationMin = 20,
    this.latitude,
    this.longitude,
    this.calcMethod,
    this.updatedAt,
  });

  /// Sensible starter defaults before the user saves custom prayer times.
  factory PrayerSettings.defaults() => const PrayerSettings(
    times: {
      PrayerName.fajr: ClockTime(hour: 5, minute: 0),
      PrayerName.dhuhr: ClockTime(hour: 13, minute: 0),
      PrayerName.asr: ClockTime(hour: 16, minute: 30),
      PrayerName.maghrib: ClockTime(hour: 17, minute: 30),
      PrayerName.isha: ClockTime(hour: 19, minute: 0),
    },
  );

  final String mode;
  final Map<PrayerName, ClockTime> times;
  final int defaultDurationMin;
  final double? latitude;
  final double? longitude;
  final String? calcMethod;
  final DateTime? updatedAt;

  PrayerSettings copyWith({
    String? mode,
    Map<PrayerName, ClockTime>? times,
    int? defaultDurationMin,
    double? Function()? latitude,
    double? Function()? longitude,
    String? Function()? calcMethod,
  }) {
    return PrayerSettings(
      mode: mode ?? this.mode,
      times: times ?? this.times,
      defaultDurationMin: defaultDurationMin ?? this.defaultDurationMin,
      latitude: latitude != null ? latitude() : this.latitude,
      longitude: longitude != null ? longitude() : this.longitude,
      calcMethod: calcMethod != null ? calcMethod() : this.calcMethod,
      updatedAt: updatedAt,
    );
  }
}
