import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/features/prayer/domain/prayer_repository.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/features/prayer/presentation/providers/prayer_providers.dart';
import 'package:life_tracker/features/prayer/presentation/screens/prayer_screen.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:material_ui/material_ui.dart';

class _FakePrayerRepo implements PrayerRepository {
  final List<DayCard> cards = [];
  PrayerSettings settings = PrayerSettings.defaults();

  @override
  Future<PrayerSettings> fetchSettings() async => settings;

  @override
  Future<PrayerSettings> saveSettings(PrayerSettings s) async => settings = s;

  @override
  Future<Map<PrayerName, String>> ensurePrayerTags() async => {
    for (final p in PrayerName.values) p: 'tag-${p.name}',
  };

  @override
  Future<List<DayCard>> fetchPrayerCardsInRange({
    required DateTime startDate,
    required DateTime endDate,
    required Set<String> prayerTagIds,
  }) async => List.unmodifiable(cards);

  @override
  Future<int> insertPrayerCards(List<PrayerCardDraft> drafts) async {
    for (var i = 0; i < drafts.length; i++) {
      final d = drafts[i];
      cards.add(
        DayCard(
          id: 'p-$i',
          tagId: d.tagId,
          cardDate: d.cardDate,
          title: d.title,
          startTime: d.startTime,
          endTime: d.endTime,
          note: d.note,
        ),
      );
    }
    return drafts.length;
  }
}

void main() {
  const tags = [
    Tag(id: 'prayer', name: 'Prayer', color: '#10B981'),
    Tag(id: 'tag-fajr', name: 'Fajr', parentId: 'prayer'),
    Tag(id: 'tag-dhuhr', name: 'Dhuhr', parentId: 'prayer'),
    Tag(id: 'tag-asr', name: 'Asr', parentId: 'prayer'),
    Tag(id: 'tag-maghrib', name: 'Maghrib', parentId: 'prayer'),
    Tag(id: 'tag-isha', name: 'Isha', parentId: 'prayer'),
  ];

  testWidgets(
    'PrayerScreen displays waqt windows and schedules all 5 prayers',
    (tester) async {
      final repo = _FakePrayerRepo()
        ..settings = PrayerSettings.defaults().copyWith(
          mode: 'auto',
          latitude: () => 23.8103,
          longitude: () => 90.4125,
          calcMethod: () => 'karachi:hanafi',
        );

      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            currentAuthUserProvider.overrideWithValue(const AuthUser(id: 'u1')),
            tagCatalogProvider.overrideWith((ref) async => tags),
            prayerRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(home: PrayerScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0 of 5 prayers completed today'), findsOneWidget);
      expect(find.textContaining('Sunrise '), findsOneWidget);
      expect(find.text('Pick time'), findsNWidgets(5));
      expect(find.text("Schedule today's prayers"), findsOneWidget);

      // Open the interactive scheduling sheet.
      await tester.tap(find.text("Schedule today's prayers"));
      await tester.pumpAndSettle();

      expect(find.textContaining('Waqt: '), findsNWidgets(5));
      expect(find.text('Add 5 prayer cards'), findsOneWidget);

      await tester.tap(find.text('Add 5 prayer cards'));
      await tester.pumpAndSettle();

      expect(repo.cards.length, 5);
      expect(
        repo.cards.every(
          (c) => (c.note ?? '').startsWith('Waqt: ') && c.note!.contains('–'),
        ),
        isTrue,
      );
      expect(find.text('Added 5 prayer cards to Today.'), findsOneWidget);
      expect(find.text('All 5 prayers scheduled for today'), findsOneWidget);
    },
  );

  testWidgets('tapping a single prayer row pre-selects only that prayer', (
    tester,
  ) async {
    final repo = _FakePrayerRepo()
      ..settings = PrayerSettings.defaults().copyWith(
        mode: 'auto',
        latitude: () => 23.8103,
        longitude: () => 90.4125,
        calcMethod: () => 'karachi:hanafi',
      );

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          currentAuthUserProvider.overrideWithValue(const AuthUser(id: 'u1')),
          tagCatalogProvider.overrideWith((ref) async => tags),
          prayerRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: PrayerScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Tap Dhuhr row to schedule just Dhuhr.
    await tester.tap(find.text('Dhuhr'));
    await tester.pumpAndSettle();

    expect(find.text('Add 1 prayer card'), findsOneWidget);
    await tester.tap(find.text('Add 1 prayer card'));
    await tester.pumpAndSettle();

    expect(repo.cards.length, 1);
    expect(repo.cards.single.title, 'Dhuhr');
    expect(repo.cards.single.note, startsWith('Waqt: '));
    expect(find.text('Added 1 prayer card to Today.'), findsOneWidget);
    expect(find.text('Pick time'), findsNWidgets(4));
  });
}
