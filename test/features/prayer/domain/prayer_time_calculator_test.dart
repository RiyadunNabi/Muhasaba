import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/prayer/domain/auto_prayer_time_provider.dart';
import 'package:life_tracker/features/prayer/domain/prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_stats.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_calculator.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';

class _SettingsOnlyRepo implements PrayerRepository {
  _SettingsOnlyRepo(this.settings);
  PrayerSettings settings;

  @override
  Future<PrayerSettings> fetchSettings() async => settings;

  @override
  Future<PrayerSettings> saveSettings(PrayerSettings s) async => settings = s;

  @override
  Future<Map<PrayerName, String>> ensurePrayerTags() async => {};

  @override
  Future<List<DayCard>> fetchPrayerCardsInRange({
    required DateTime startDate,
    required DateTime endDate,
    required Set<String> prayerTagIds,
  }) async => const [];

  @override
  Future<int> insertPrayerCards(List<PrayerCardDraft> drafts) async => 0;
}

void main() {
  group('PrayerTimeCalculator', () {
    test('calculates accurate Dhaka winter times (Karachi / Hanafi)', () {
      final times = PrayerTimeCalculator.calculate(
        date: DateTime(2026, 11, 30),
        latitude: 23.8103,
        longitude: 90.4125,
        timezoneOffsetHours: 6.0,
      );

      final fajr = times[PrayerName.fajr]!;
      final dhuhr = times[PrayerName.dhuhr]!;
      final asr = times[PrayerName.asr]!;
      final maghrib = times[PrayerName.maghrib]!;
      final isha = times[PrayerName.isha]!;

      // Strictly chronological through the day.
      expect(fajr.totalMinutes, lessThan(dhuhr.totalMinutes));
      expect(dhuhr.totalMinutes, lessThan(asr.totalMinutes));
      expect(asr.totalMinutes, lessThan(maghrib.totalMinutes));
      expect(maghrib.totalMinutes, lessThan(isha.totalMinutes));

      // Verify against astronomical timetable for Dhaka on Nov 30 (±3 min).
      expect(fajr.totalMinutes, inInclusiveRange(5 * 60 + 1, 5 * 60 + 7));
      expect(dhuhr.totalMinutes, inInclusiveRange(11 * 60 + 46, 11 * 60 + 51));
      expect(asr.totalMinutes, inInclusiveRange(15 * 60 + 32, 15 * 60 + 39));
      expect(maghrib.totalMinutes, inInclusiveRange(17 * 60 + 8, 17 * 60 + 14));
      expect(isha.totalMinutes, inInclusiveRange(18 * 60 + 27, 18 * 60 + 33));
    });

    test('Hanafi Asr is later than Shafi Asr', () {
      final date = DateTime(2026, 11, 30);
      final hanafi = PrayerTimeCalculator.calculate(
        date: date,
        latitude: 23.8103,
        longitude: 90.4125,
        timezoneOffsetHours: 6.0,
      )[PrayerName.asr]!;
      final shafi = PrayerTimeCalculator.calculate(
        date: date,
        latitude: 23.8103,
        longitude: 90.4125,
        config: const PrayerCalcConfig(madhab: AsrMadhab.shafi),
        timezoneOffsetHours: 6.0,
      )[PrayerName.asr]!;

      expect(hanafi.totalMinutes, greaterThan(shafi.totalMinutes + 25));
    });

    test('Umm al-Qura sets Isha exactly 90 minutes after Maghrib', () {
      final times = PrayerTimeCalculator.calculate(
        date: DateTime(2026, 11, 30),
        latitude: 21.4225,
        longitude: 39.8262,
        config: const PrayerCalcConfig(
          method: PrayerCalcMethod.ummAlQura,
          madhab: AsrMadhab.shafi,
        ),
        timezoneOffsetHours: 3.0,
      );

      expect(
        times[PrayerName.isha]!.totalMinutes -
            times[PrayerName.maghrib]!.totalMinutes,
        90,
      );
    });

    test('high-latitude summer does not produce NaN or crash', () {
      final times = PrayerTimeCalculator.calculate(
        date: DateTime(2026, 6, 21),
        latitude: 64.1466,
        longitude: -21.9426,
        config: const PrayerCalcConfig(method: PrayerCalcMethod.mwl),
        timezoneOffsetHours: 0.0,
      );

      expect(times.length, 5);
    });

    test(
      'calculateSchedule returns sunrise and all 5 start-to-end windows',
      () {
        final schedule = PrayerTimeCalculator.calculateSchedule(
          date: DateTime(2026, 11, 30),
          latitude: 23.8103,
          longitude: 90.4125,
          timezoneOffsetHours: 6.0,
        );

        final fajr = schedule.times[PrayerName.fajr]!;
        final dhuhr = schedule.times[PrayerName.dhuhr]!;
        final asr = schedule.times[PrayerName.asr]!;
        final maghrib = schedule.times[PrayerName.maghrib]!;
        final isha = schedule.times[PrayerName.isha]!;

        // Sunrise for Dhaka on Nov 30 is ~6:24 AM, strictly between Fajr and Dhuhr.
        expect(
          schedule.sunrise.totalMinutes,
          inInclusiveRange(6 * 60 + 20, 6 * 60 + 28),
        );
        expect(schedule.sunrise.totalMinutes, greaterThan(fajr.totalMinutes));
        expect(schedule.sunrise.totalMinutes, lessThan(dhuhr.totalMinutes));

        expect(
          schedule.windows[PrayerName.fajr],
          PrayerWindow(start: fajr, end: schedule.sunrise),
        );
        expect(
          schedule.windows[PrayerName.dhuhr],
          PrayerWindow(start: dhuhr, end: asr),
        );
        expect(
          schedule.windows[PrayerName.asr],
          PrayerWindow(start: asr, end: maghrib),
        );
        expect(
          schedule.windows[PrayerName.maghrib],
          PrayerWindow(start: maghrib, end: isha),
        );
        expect(
          schedule.windows[PrayerName.isha],
          PrayerWindow(start: isha, end: fajr),
        );
      },
    );

    test(
      'PrayerWindow.contains handles daytime and overnight Isha windows',
      () {
        const dhuhrWindow = PrayerWindow(
          start: ClockTime(hour: 11, minute: 48),
          end: ClockTime(hour: 15, minute: 35),
        );
        expect(
          dhuhrWindow.contains(const ClockTime(hour: 13, minute: 15)),
          isTrue,
        );
        expect(
          dhuhrWindow.contains(const ClockTime(hour: 11, minute: 48)),
          isTrue,
        );
        expect(
          dhuhrWindow.contains(const ClockTime(hour: 16, minute: 0)),
          isFalse,
        );
        expect(dhuhrWindow.format12Hour(), '11:48 AM – 3:35 PM');

        const ishaWindow = PrayerWindow(
          start: ClockTime(hour: 18, minute: 30),
          end: ClockTime(hour: 5, minute: 4),
        );
        expect(
          ishaWindow.contains(const ClockTime(hour: 21, minute: 0)),
          isTrue,
        );
        expect(
          ishaWindow.contains(const ClockTime(hour: 2, minute: 0)),
          isTrue,
        );
        expect(
          ishaWindow.contains(const ClockTime(hour: 14, minute: 0)),
          isFalse,
        );
      },
    );
  });

  group('PrayerCalcConfig & ConfigurablePrayerTimeProvider', () {
    test('round-trips calc_method wire format', () {
      const cfg = PrayerCalcConfig(
        method: PrayerCalcMethod.ummAlQura,
        madhab: AsrMadhab.shafi,
      );
      final parsed = PrayerCalcConfig.parse(cfg.toWire());
      expect(parsed.method, PrayerCalcMethod.ummAlQura);
      expect(parsed.madhab, AsrMadhab.shafi);
    });

    test('switches between auto and manual modes seamlessly', () async {
      final manualDefaults = PrayerSettings.defaults();
      final repo = _SettingsOnlyRepo(manualDefaults);
      final provider = ConfigurablePrayerTimeProvider(
        repo,
        timezoneOffsetHours: 6.0,
      );

      final manualSchedule = await provider.getPrayerTimes(
        DateTime(2026, 11, 30),
      );
      expect(
        manualSchedule.times[PrayerName.dhuhr],
        const ClockTime(hour: 13, minute: 0),
      );

      // Flip to auto (Dhaka).
      repo.settings = manualDefaults.copyWith(
        mode: 'auto',
        latitude: () => 23.8103,
        longitude: () => 90.4125,
        calcMethod: () => 'karachi:hanafi',
      );
      final autoSchedule = await provider.getPrayerTimes(
        DateTime(2026, 11, 30),
      );
      expect(autoSchedule.times[PrayerName.dhuhr]!.hour, 11);
    });

    test('SavePrayerSettings rejects auto mode without coordinates', () {
      final repo = _SettingsOnlyRepo(PrayerSettings.defaults());
      expect(
        () => SavePrayerSettings(repo)(
          PrayerSettings.defaults().copyWith(mode: 'auto'),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });
}
