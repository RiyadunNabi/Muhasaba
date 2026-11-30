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

/// The valid Islamic time window (waqt) for a single prayer: [start] to [end].
///
/// - Fajr: Fajr start → Sunrise
/// - Dhuhr: Dhuhr start → Asr start
/// - Asr: Asr start → Maghrib start
/// - Maghrib: Maghrib start → Isha start
/// - Isha: Isha start → next Fajr start (wraps past midnight)
class PrayerWindow {
  const PrayerWindow({required this.start, this.end});

  final ClockTime start;
  final ClockTime? end;

  /// Human-readable 12-hour window such as `11:48 AM – 3:35 PM`.
  String format12Hour() => end != null
      ? '${start.to12HourString()} – ${end!.to12HourString()}'
      : start.to12HourString();

  /// Whether [time] falls inside this prayer's valid window (handles Isha's
  /// overnight window cleanly).
  bool contains(ClockTime time) {
    final e = end;
    if (e == null) return true;
    final t = time.totalMinutes;
    final s = start.totalMinutes;
    final endM = e.totalMinutes;
    if (endM >= s) {
      return t >= s && t <= endM;
    }
    // Overnight window (e.g. Isha 6:30 PM → Fajr 5:04 AM).
    return t >= s || t <= endM;
  }

  @override
  bool operator ==(Object other) =>
      other is PrayerWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// Start and end windows for the five daily prayers on a specific calendar date.
class DailyPrayerTimes {
  const DailyPrayerTimes({
    required this.date,
    required this.times,
    this.windows = const {},
    this.sunrise,
    this.defaultDurationMinutes = 20,
  });

  final DateTime date;
  final Map<PrayerName, ClockTime> times;

  /// Valid waqt window (`start` → `end`) for each prayer.
  final Map<PrayerName, PrayerWindow> windows;

  /// Astronomical sunrise (end of Fajr window), when known.
  final ClockTime? sunrise;

  final int defaultDurationMinutes;

  /// Returns the [PrayerWindow] for [prayer], deriving sensible fallbacks from
  /// [times] if [windows] was omitted.
  PrayerWindow? windowFor(PrayerName prayer) {
    final explicit = windows[prayer];
    if (explicit != null) return explicit;
    final start = times[prayer];
    if (start == null) return null;
    final end = switch (prayer) {
      PrayerName.fajr => sunrise,
      PrayerName.dhuhr => times[PrayerName.asr],
      PrayerName.asr => times[PrayerName.maghrib],
      PrayerName.maghrib => times[PrayerName.isha],
      PrayerName.isha => times[PrayerName.fajr],
    };
    return PrayerWindow(start: start, end: end);
  }
}

/// Strategy interface for obtaining prayer times (spec §4.3 & §11.3).
///
/// Supports both `ManualPrayerTimeProvider` and `AutoPrayerTimeProvider`
/// seamlessly behind this contract.
abstract interface class PrayerTimeProvider {
  Future<DailyPrayerTimes> getPrayerTimes(DateTime date);
}
