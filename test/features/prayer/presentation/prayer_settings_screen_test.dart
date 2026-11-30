import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/features/prayer/domain/location_service.dart';
import 'package:life_tracker/features/prayer/domain/prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/features/prayer/presentation/providers/prayer_providers.dart';
import 'package:life_tracker/features/prayer/presentation/screens/prayer_settings_screen.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:material_ui/material_ui.dart';

class _FakePrayerRepo implements PrayerRepository {
  PrayerSettings settings = PrayerSettings.defaults();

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

class _FakeLocationService implements LocationService {
  @override
  Future<GeoCoordinates> getCurrentCoordinates() async =>
      const GeoCoordinates(latitude: 24.8949, longitude: 91.8687);
}

void main() {
  testWidgets('PrayerSettingsScreen configures Auto mode via GPS and saves', (
    tester,
  ) async {
    final repo = _FakePrayerRepo();

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          currentAuthUserProvider.overrideWithValue(const AuthUser(id: 'u1')),
          prayerRepositoryProvider.overrideWithValue(repo),
          locationServiceProvider.overrideWithValue(_FakeLocationService()),
        ],
        child: const MaterialApp(home: PrayerSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Switch to Auto (Location) mode.
    await tester.tap(find.text('Auto (Location)'));
    await tester.pumpAndSettle();

    // Detect location via mocked GPS service.
    await tester.tap(find.text('Use my current location (GPS)'));
    await tester.pumpAndSettle();

    expect(find.text('24.8949'), findsOneWidget);
    expect(find.text('91.8687'), findsOneWidget);

    // Save button is pinned at the bottom — tap directly without scrolling.
    await tester.tap(find.text('Save prayer settings'));
    await tester.pumpAndSettle();

    expect(repo.settings.mode, 'auto');
    expect(repo.settings.latitude, closeTo(24.8949, 0.001));
    expect(repo.settings.longitude, closeTo(91.8687, 0.001));
    expect(repo.settings.calcMethod, 'karachi:hanafi');
  });
}
