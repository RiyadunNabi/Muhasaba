import 'dart:math' as math;

import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

/// Standard Islamic prayer time calculation conventions.
enum PrayerCalcMethod {
  karachi(
    id: 'karachi',
    displayName: 'Karachi (South Asia / Bangladesh)',
    fajrAngle: 18.0,
    ishaAngle: 18.0,
  ),
  mwl(
    id: 'mwl',
    displayName: 'Muslim World League',
    fajrAngle: 18.0,
    ishaAngle: 17.0,
  ),
  isna(
    id: 'isna',
    displayName: 'ISNA (North America)',
    fajrAngle: 15.0,
    ishaAngle: 15.0,
  ),
  ummAlQura(
    id: 'umm_al_qura',
    displayName: 'Umm al-Qura (Makkah)',
    fajrAngle: 18.5,
    ishaIntervalMinutes: 90,
  ),
  egyptian(
    id: 'egyptian',
    displayName: 'Egyptian General Authority',
    fajrAngle: 19.5,
    ishaAngle: 17.5,
  ),
  singapore(
    id: 'singapore',
    displayName: 'MUIS (Singapore / Malaysia)',
    fajrAngle: 20.0,
    ishaAngle: 18.0,
  ),
  dubai(id: 'dubai', displayName: 'Dubai', fajrAngle: 18.2, ishaAngle: 18.2),
  turkey(
    id: 'turkey',
    displayName: 'Diyanet (Turkey)',
    fajrAngle: 18.0,
    ishaAngle: 17.0,
  );

  const PrayerCalcMethod({
    required this.id,
    required this.displayName,
    required this.fajrAngle,
    this.ishaAngle,
    this.ishaIntervalMinutes,
  });

  final String id;
  final String displayName;
  final double fajrAngle;
  final double? ishaAngle;
  final int? ishaIntervalMinutes;

  static PrayerCalcMethod fromId(String? id) {
    for (final m in values) {
      if (m.id == id) return m;
    }
    return PrayerCalcMethod.karachi;
  }
}

/// Juristic school for Asr shadow ratio.
enum AsrMadhab {
  hanafi(id: 'hanafi', displayName: 'Hanafi (2× shadow)', shadowFactor: 2),
  shafi(
    id: 'shafi',
    displayName: "Shafi'i / Maliki / Hanbali (1× shadow)",
    shadowFactor: 1,
  );

  const AsrMadhab({
    required this.id,
    required this.displayName,
    required this.shadowFactor,
  });

  final String id;
  final String displayName;
  final int shadowFactor;

  static AsrMadhab fromId(String? id) {
    for (final m in values) {
      if (m.id == id) return m;
    }
    return AsrMadhab.hanafi;
  }
}

/// Combined method + madhab configuration stored in `prayer_settings.calc_method`
/// as `<method>:<madhab>` (e.g. `karachi:hanafi`) so no DB migration is needed.
class PrayerCalcConfig {
  const PrayerCalcConfig({
    this.method = PrayerCalcMethod.karachi,
    this.madhab = AsrMadhab.hanafi,
  });

  factory PrayerCalcConfig.parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const PrayerCalcConfig();
    final parts = raw.split(':');
    return PrayerCalcConfig(
      method: PrayerCalcMethod.fromId(parts.first.trim()),
      madhab: parts.length > 1
          ? AsrMadhab.fromId(parts[1].trim())
          : AsrMadhab.hanafi,
    );
  }

  final PrayerCalcMethod method;
  final AsrMadhab madhab;

  String toWire() => '${method.id}:${madhab.id}';
}

/// Preset city coordinates for 1-tap auto setup without requiring GPS.
class PrayerCityPreset {
  const PrayerCityPreset({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.defaultMethod,
    required this.defaultMadhab,
  });

  final String name;
  final double latitude;
  final double longitude;
  final PrayerCalcMethod defaultMethod;
  final AsrMadhab defaultMadhab;

  static const List<PrayerCityPreset> presets = [
    PrayerCityPreset(
      name: 'Dhaka',
      latitude: 23.8103,
      longitude: 90.4125,
      defaultMethod: PrayerCalcMethod.karachi,
      defaultMadhab: AsrMadhab.hanafi,
    ),
    PrayerCityPreset(
      name: 'Chattogram',
      latitude: 22.3569,
      longitude: 91.7832,
      defaultMethod: PrayerCalcMethod.karachi,
      defaultMadhab: AsrMadhab.hanafi,
    ),
    PrayerCityPreset(
      name: 'Sylhet',
      latitude: 24.8949,
      longitude: 91.8687,
      defaultMethod: PrayerCalcMethod.karachi,
      defaultMadhab: AsrMadhab.hanafi,
    ),
    PrayerCityPreset(
      name: 'Rajshahi',
      latitude: 24.3745,
      longitude: 88.6042,
      defaultMethod: PrayerCalcMethod.karachi,
      defaultMadhab: AsrMadhab.hanafi,
    ),
    PrayerCityPreset(
      name: 'Khulna',
      latitude: 22.8456,
      longitude: 89.5403,
      defaultMethod: PrayerCalcMethod.karachi,
      defaultMadhab: AsrMadhab.hanafi,
    ),
    PrayerCityPreset(
      name: 'Makkah',
      latitude: 21.4225,
      longitude: 39.8262,
      defaultMethod: PrayerCalcMethod.ummAlQura,
      defaultMadhab: AsrMadhab.shafi,
    ),
    PrayerCityPreset(
      name: 'Madinah',
      latitude: 24.4672,
      longitude: 39.6111,
      defaultMethod: PrayerCalcMethod.ummAlQura,
      defaultMadhab: AsrMadhab.shafi,
    ),
    PrayerCityPreset(
      name: 'Dubai',
      latitude: 25.2048,
      longitude: 55.2708,
      defaultMethod: PrayerCalcMethod.dubai,
      defaultMadhab: AsrMadhab.shafi,
    ),
    PrayerCityPreset(
      name: 'Kuala Lumpur',
      latitude: 3.1390,
      longitude: 101.6869,
      defaultMethod: PrayerCalcMethod.singapore,
      defaultMadhab: AsrMadhab.shafi,
    ),
    PrayerCityPreset(
      name: 'London',
      latitude: 51.5072,
      longitude: -0.1276,
      defaultMethod: PrayerCalcMethod.mwl,
      defaultMadhab: AsrMadhab.shafi,
    ),
    PrayerCityPreset(
      name: 'New York',
      latitude: 40.7128,
      longitude: -74.0060,
      defaultMethod: PrayerCalcMethod.isna,
      defaultMadhab: AsrMadhab.shafi,
    ),
  ];
}

/// Result of astronomical prayer calculation including sunrise and full
/// start→end waqt windows for all 5 prayers.
class CalculatedPrayerSchedule {
  const CalculatedPrayerSchedule({
    required this.times,
    required this.windows,
    required this.sunrise,
  });

  final Map<PrayerName, ClockTime> times;
  final Map<PrayerName, PrayerWindow> windows;
  final ClockTime sunrise;
}

/// Pure-Dart astronomical prayer time calculator based on the USNO /
/// PrayTimes.org solar position algorithm (2-pass iterative refinement).
abstract final class PrayerTimeCalculator {
  /// Calculates the 5 daily prayer start times for [date] at ([latitude],
  /// [longitude]).
  static Map<PrayerName, ClockTime> calculate({
    required DateTime date,
    required double latitude,
    required double longitude,
    PrayerCalcConfig config = const PrayerCalcConfig(),
    double? timezoneOffsetHours,
  }) => calculateSchedule(
    date: date,
    latitude: latitude,
    longitude: longitude,
    config: config,
    timezoneOffsetHours: timezoneOffsetHours,
  ).times;

  /// Calculates full prayer start & end windows (including Sunrise as Fajr's
  /// end time) for [date] at ([latitude], [longitude]).
  ///
  /// [timezoneOffsetHours] defaults to the device's local UTC offset on [date]
  /// (e.g. `6.0` for UTC+6 Bangladesh). Pass explicitly in tests for
  /// timezone-independent assertions.
  static CalculatedPrayerSchedule calculateSchedule({
    required DateTime date,
    required double latitude,
    required double longitude,
    PrayerCalcConfig config = const PrayerCalcConfig(),
    double? timezoneOffsetHours,
  }) {
    final localDate = DateTime(date.year, date.month, date.day);
    final tzHours =
        timezoneOffsetHours ?? (localDate.timeZoneOffset.inMinutes / 60.0);
    final jDate =
        _julianDate(localDate.year, localDate.month, localDate.day) -
        longitude / (15.0 * 24.0);

    // Initial approximate fractions of day (solar hours / 24).
    var fajr = 5.0 / 24.0;
    var sunrise = 6.0 / 24.0;
    var dhuhr = 12.0 / 24.0;
    var asr = 15.0 / 24.0;
    var maghrib = 18.0 / 24.0;
    var isha = 19.0 / 24.0;

    // Two refinement passes converge to sub-second solar precision.
    for (var pass = 0; pass < 2; pass++) {
      sunrise = _sunAngleTime(
        jDate: jDate + sunrise,
        latitude: latitude,
        angle: 0.833,
        ccw: true,
      );
      maghrib = _sunAngleTime(
        jDate: jDate + maghrib,
        latitude: latitude,
        angle: 0.833,
        ccw: false,
      );
      dhuhr = _midDay(jDate + dhuhr);
      asr = _asrTime(
        jDate: jDate + asr,
        latitude: latitude,
        shadowFactor: config.madhab.shadowFactor,
      );

      final nightHours = _fixHour(sunrise - maghrib);
      final rawFajr = _sunAngleTime(
        jDate: jDate + fajr,
        latitude: latitude,
        angle: config.method.fajrAngle,
        ccw: true,
      );
      fajr = rawFajr.isNaN ? (sunrise - nightHours / 7.0) : rawFajr;

      if (config.method.ishaIntervalMinutes != null) {
        isha = maghrib + config.method.ishaIntervalMinutes! / 60.0;
      } else {
        final rawIsha = _sunAngleTime(
          jDate: jDate + isha,
          latitude: latitude,
          angle: config.method.ishaAngle ?? 18.0,
          ccw: false,
        );
        isha = rawIsha.isNaN ? (maghrib + nightHours / 7.0) : rawIsha;
      }

      // Normalize to fraction of day for the second pass.
      if (pass == 0) {
        fajr /= 24.0;
        sunrise /= 24.0;
        dhuhr /= 24.0;
        asr /= 24.0;
        maghrib /= 24.0;
        isha /= 24.0;
      }
    }

    final shift = tzHours - longitude / 15.0;
    final fajrClock = _hoursToClockTime(fajr + shift);
    final sunriseClock = _hoursToClockTime(sunrise + shift);
    // Standard +1 minute zenith safety margin for Dhuhr.
    final dhuhrClock = _hoursToClockTime(dhuhr + shift + 1.0 / 60.0);
    final asrClock = _hoursToClockTime(asr + shift);
    final maghribClock = _hoursToClockTime(maghrib + shift);
    final ishaClock = _hoursToClockTime(isha + shift);

    final times = {
      PrayerName.fajr: fajrClock,
      PrayerName.dhuhr: dhuhrClock,
      PrayerName.asr: asrClock,
      PrayerName.maghrib: maghribClock,
      PrayerName.isha: ishaClock,
    };

    final windows = {
      PrayerName.fajr: PrayerWindow(start: fajrClock, end: sunriseClock),
      PrayerName.dhuhr: PrayerWindow(start: dhuhrClock, end: asrClock),
      PrayerName.asr: PrayerWindow(start: asrClock, end: maghribClock),
      PrayerName.maghrib: PrayerWindow(start: maghribClock, end: ishaClock),
      PrayerName.isha: PrayerWindow(start: ishaClock, end: fajrClock),
    };

    return CalculatedPrayerSchedule(
      times: times,
      windows: windows,
      sunrise: sunriseClock,
    );
  }

  static double _julianDate(int year, int month, int day) {
    var y = year;
    var m = month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    return (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        day +
        b -
        1524.5;
  }

  static ({double decl, double eqt}) _sunPosition(double jd) {
    final d = jd - 2451545.0;
    final g = _fixAngle(357.529 + 0.98560028 * d);
    final q = _fixAngle(280.459 + 0.98564736 * d);
    final l = _fixAngle(q + 1.915 * _sinD(g) + 0.020 * _sinD(2 * g));
    final e = 23.439 - 0.00000036 * d;

    final ra = _atan2D(_cosD(e) * _sinD(l), _cosD(l)) / 15.0;
    final decl = _asinD(_sinD(e) * _sinD(l));

    var eqt = q / 15.0 - _fixHour(ra);
    if (eqt > 12) eqt -= 24;
    if (eqt < -12) eqt += 24;

    return (decl: decl, eqt: eqt);
  }

  static double _midDay(double jd) {
    final eqt = _sunPosition(jd).eqt;
    return _fixHour(12.0 - eqt);
  }

  static double _sunAngleTime({
    required double jDate,
    required double latitude,
    required double angle,
    required bool ccw,
  }) {
    final decl = _sunPosition(jDate).decl;
    final noon = _midDay(jDate);
    final cosH =
        (-_sinD(angle) - _sinD(latitude) * _sinD(decl)) /
        (_cosD(latitude) * _cosD(decl));
    if (cosH < -1.0 || cosH > 1.0) return double.nan;
    final t = _acosD(cosH) / 15.0;
    return noon + (ccw ? -t : t);
  }

  static double _asrTime({
    required double jDate,
    required double latitude,
    required int shadowFactor,
  }) {
    final decl = _sunPosition(jDate).decl;
    final noon = _midDay(jDate);
    final altitude = _acotD(shadowFactor + _tanD((latitude - decl).abs()));
    final cosH =
        (_sinD(altitude) - _sinD(latitude) * _sinD(decl)) /
        (_cosD(latitude) * _cosD(decl));
    final clamped = cosH.clamp(-1.0, 1.0);
    return noon + _acosD(clamped) / 15.0;
  }

  static ClockTime _hoursToClockTime(double hours) {
    final normalized = _fixHour(hours);
    final totalMin = (normalized * 60.0).round() % (24 * 60);
    return ClockTime(hour: totalMin ~/ 60, minute: totalMin % 60);
  }

  static double _dtr(double d) => d * math.pi / 180.0;
  static double _rtd(double r) => r * 180.0 / math.pi;
  static double _sinD(double d) => math.sin(_dtr(d));
  static double _cosD(double d) => math.cos(_dtr(d));
  static double _tanD(double d) => math.tan(_dtr(d));
  static double _asinD(double x) => _rtd(math.asin(x));
  static double _acosD(double x) => _rtd(math.acos(x));
  static double _atan2D(double y, double x) => _rtd(math.atan2(y, x));
  static double _acotD(double x) => _rtd(math.atan(1.0 / x));

  static double _fixAngle(double a) {
    final res = a - 360.0 * (a / 360.0).floor();
    return res < 0 ? res + 360.0 : res;
  }

  static double _fixHour(double h) {
    final res = h - 24.0 * (h / 24.0).floor();
    return res < 0 ? res + 24.0 : res;
  }
}
