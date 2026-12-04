import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/daily_tracker/data/auto_templates_store.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
import 'package:life_tracker/features/daily_tracker/presentation/screens/clock_screen.dart';
import 'package:life_tracker/features/daily_tracker/presentation/screens/daily_tracker_screen.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_daily_tracker_repositories.dart';

const _testUser = AuthUser(id: 'u1', email: 'riyad@example.com');
const _tags = [
  Tag(id: 'study', name: 'Study', color: '#3B82F6', icon: 'school'),
  Tag(id: 'coding', name: 'Coding', parentId: 'study', icon: 'code'),
  Tag(id: 'eating', name: 'Eating', color: '#F59E0B', icon: 'restaurant'),
];

Widget _buildApp({
  required FakeDailyCardRepository cardRepo,
  FakeCardTemplateRepository? templateRepo,
  AutoTemplatesStore? autoStore,
}) {
  return ProviderScope(
    retry: (_, _) => null,
    overrides: [
      isSupabaseConfiguredProvider.overrideWithValue(false),
      currentAuthUserProvider.overrideWithValue(_testUser),
      tagCatalogProvider.overrideWith((ref) async => _tags),
      dailyCardRepositoryProvider.overrideWithValue(cardRepo),
      cardTemplateRepositoryProvider.overrideWithValue(
        templateRepo ?? FakeCardTemplateRepository(),
      ),
      autoTemplatesStoreProvider.overrideWithValue(
        autoStore ?? InMemoryAutoTemplatesStore(),
      ),
    ],
    child: const MaterialApp(home: DailyTrackerScreen()),
  );
}

void main() {
  final today = dateOnly(DateTime.now());
  final yesterday = DateTime(today.year, today.month, today.day - 1);

  testWidgets('ticks cards done and updates day progress', (tester) async {
    final repo = FakeDailyCardRepository([
      DayCard(
        id: 'c1',
        tagId: 'coding',
        cardDate: today,
        title: 'Solve 2 DP problems',
        startTime: const ClockTime(hour: 9, minute: 0),
        endTime: const ClockTime(hour: 10, minute: 30),
      ),
      DayCard(
        id: 'c2',
        tagId: 'eating',
        cardDate: today,
        title: 'Breakfast',
        startTime: const ClockTime(hour: 7, minute: 0),
        endTime: const ClockTime(hour: 7, minute: 30),
      ),
    ]);

    await tester.pumpWidget(_buildApp(cardRepo: repo));
    await tester.pumpAndSettle();

    expect(find.text('0 / 2 done'), findsOneWidget);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Solve 2 DP problems'), findsOneWidget);
    expect(find.text('Study › Coding'), findsOneWidget);

    await tester.tap(find.byTooltip('Mark done').first);
    await tester.pumpAndSettle();

    expect(find.text('1 / 2 done'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets(
    'creates an untagged card by default and supports collapsible tag picker',
    (tester) async {
      final repo = FakeDailyCardRepository();

      await tester.pumpWidget(_buildApp(cardRepo: repo));
      await tester.pumpAndSettle();

      expect(find.text('No cards planned'), findsOneWidget);

      // New card defaults to Untagged without forcing a tag selection.
      await tester.tap(find.text('New card'));
      await tester.pumpAndSettle();

      expect(find.text('Untagged'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title'),
        'Read Surah Al-Kahf',
      );
      await tester.tap(find.text('Create card'));
      await tester.pumpAndSettle();

      expect(find.text('Read Surah Al-Kahf'), findsOneWidget);
      expect(repo.cards.length, 1);
      expect(repo.cards.single.tagId, 'untagged');

      // Create a second card using the collapsible tag picker to select a sub-tag.
      await tester.tap(find.text('New card'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title'),
        'Graph Algorithms',
      );
      await tester.tap(find.text('Untagged').last);
      await tester.pumpAndSettle();

      // Sub-tag "Coding" is collapsed under "Study" by default.
      expect(find.text('Study'), findsOneWidget);
      expect(find.text('Coding'), findsNothing);

      await tester.tap(find.byTooltip('Expand Study sub-tags'));
      await tester.pumpAndSettle();
      expect(find.text('Coding'), findsOneWidget);

      await tester.tap(find.text('Coding'));
      await tester.pumpAndSettle();
      expect(find.text('Study › Coding'), findsOneWidget);

      await tester.tap(find.text('Create card'));
      await tester.pumpAndSettle();

      expect(repo.cards.length, 2);
      expect(
        repo.cards.any(
          (c) => c.title == 'Graph Algorithms' && c.tagId == 'coding',
        ),
        isTrue,
      );
    },
  );

  testWidgets('copies selected cards from previous plan and adds templates', (
    tester,
  ) async {
    final twoDaysAgo = DateTime(today.year, today.month, today.day - 2);
    final cardRepo = FakeDailyCardRepository([
      DayCard(
        id: 'y1',
        tagId: 'study',
        cardDate: yesterday,
        title: 'Morning Review',
        status: CardStatus.done,
      ),
      DayCard(
        id: 'y2',
        tagId: 'eating',
        cardDate: yesterday,
        title: 'Dinner',
        status: CardStatus.done,
      ),
      DayCard(
        id: 'd2',
        tagId: 'study',
        cardDate: twoDaysAgo,
        title: 'Older Session',
      ),
    ]);
    final templateRepo = FakeCardTemplateRepository(const [
      CardTemplate(
        id: 'tpl-1',
        tagId: 'eating',
        title: 'Breakfast',
        defaultStart: ClockTime(hour: 7, minute: 0),
        defaultEnd: ClockTime(hour: 7, minute: 30),
      ),
    ]);

    await tester.pumpWidget(
      _buildApp(cardRepo: cardRepo, templateRepo: templateRepo),
    );
    await tester.pumpAndSettle();

    // Open "Copy previous plan" sheet from empty state quick button.
    await tester.tap(find.text('Copy previous plan'));
    await tester.pumpAndSettle();

    expect(find.text('Morning Review'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Copy 2 cards'), findsOneWidget);

    // Uncheck "Dinner" to copy only "Morning Review".
    await tester.tap(find.text('Dinner'));
    await tester.pumpAndSettle();
    expect(find.text('Copy 1 card'), findsOneWidget);

    await tester.tap(find.text('Copy 1 card'));
    await tester.pumpAndSettle();
    expect(find.text('Morning Review'), findsOneWidget);
    expect(find.text('Dinner'), findsNothing);

    // Switch to 2 days ago via AppBar Copy previous plan button.
    await tester.tap(find.byTooltip('Copy previous plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 days ago'));
    await tester.pumpAndSettle();
    expect(find.text('Older Session'), findsOneWidget);
    await tester.tap(find.text('Copy 1 card'));
    await tester.pumpAndSettle();
    expect(find.text('Older Session'), findsOneWidget);

    // Add Breakfast from templates via Day tools menu.
    await tester.tap(find.byTooltip('Day tools'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add from templates'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Breakfast'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 1 card'));
    await tester.pumpAndSettle();

    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('0 / 3 done'), findsOneWidget);
  });

  testWidgets('shows offline error view and recovers on Retry', (tester) async {
    final repo = FakeDailyCardRepository([
      DayCard(id: 'c1', tagId: 'study', cardDate: today, title: 'Deep work'),
    ])..failWith = const NetworkFailure();

    await tester.pumpWidget(_buildApp(cardRepo: repo));
    await tester.pumpAndSettle();

    expect(find.text('You appear to be offline'), findsOneWidget);

    repo.failWith = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Deep work'), findsOneWidget);
  });

  testWidgets('auto-adds enabled recurring templates once per day on Today', (
    tester,
  ) async {
    final cardRepo = FakeDailyCardRepository();
    final templateRepo = FakeCardTemplateRepository(const [
      CardTemplate(
        id: 'tpl-auto',
        tagId: 'eating',
        title: 'Morning Breakfast',
        defaultStart: ClockTime(hour: 7, minute: 0),
        defaultEnd: ClockTime(hour: 7, minute: 30),
      ),
    ]);
    final autoStore = InMemoryAutoTemplatesStore(
      initialAutoIds: const {'tpl-auto'},
      userId: _testUser.id,
    );

    await tester.pumpWidget(
      _buildApp(
        cardRepo: cardRepo,
        templateRepo: templateRepo,
        autoStore: autoStore,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Morning Breakfast'), findsOneWidget);
    expect(cardRepo.cards.length, 1);

    // Deleting the auto-added card today should not re-add it on reload.
    await cardRepo.deleteCard(cardRepo.cards.single.id);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      _buildApp(
        cardRepo: cardRepo,
        templateRepo: templateRepo,
        autoStore: autoStore,
      ),
    );
    await tester.pumpAndSettle();

    expect(cardRepo.cards, isEmpty);
    expect(find.text('No cards planned'), findsOneWidget);
  });

  testWidgets('ClockScreen renders full 24h dial synced with selected date', (
    tester,
  ) async {
    final repo = FakeDailyCardRepository([
      DayCard(
        id: 'c1',
        tagId: 'study',
        cardDate: today,
        title: 'Algorithm Study',
        startTime: const ClockTime(hour: 10, minute: 0),
        endTime: const ClockTime(hour: 12, minute: 0),
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          isSupabaseConfiguredProvider.overrideWithValue(false),
          currentAuthUserProvider.overrideWithValue(_testUser),
          tagCatalogProvider.overrideWith((ref) async => _tags),
          dailyCardRepositoryProvider.overrideWithValue(repo),
          cardTemplateRepositoryProvider.overrideWithValue(
            FakeCardTemplateRepository(),
          ),
          autoTemplatesStoreProvider.overrideWithValue(
            InMemoryAutoTemplatesStore(),
          ),
        ],
        child: const MaterialApp(home: ClockScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('24h Clock'), findsOneWidget);
    expect(find.byKey(const ValueKey('clock_24h_dial')), findsOneWidget);
    expect(find.text('Outer: Day (6 AM – 6 PM)'), findsOneWidget);
    expect(find.text('2h scheduled'), findsOneWidget);
    expect(find.text('Scheduled blocks'), findsNothing);

    // Stepping to previous day shows the jump-back Today pill.
    await tester.tap(find.byTooltip('Previous day'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('2h scheduled'), findsNothing);
  });

  testWidgets(
    'DailyTrackerScreen opens on Hourly Timeline by default and toggles to Card List',
    (tester) async {
      final repo = FakeDailyCardRepository([
        DayCard(
          id: 'p-fajr',
          tagId: 'study',
          cardDate: today,
          title: 'Fajr',
          startTime: const ClockTime(hour: 5, minute: 15),
          endTime: const ClockTime(hour: 5, minute: 35),
        ),
      ]);

      await tester.pumpWidget(_buildApp(cardRepo: repo));
      await tester.pumpAndSettle();

      // Default Daily view is the Hourly Timeline showing hour rows.
      expect(find.text('05:00 AM'), findsOneWidget);
      expect(find.text('06:00 AM'), findsOneWidget);
      expect(find.text('Fajr'), findsOneWidget);
      expect(find.byTooltip('Switch to Card List'), findsOneWidget);

      // One-tap toggle switches to Card List and back to Hourly Timeline.
      await tester.tap(find.byTooltip('Switch to Card List'));
      await tester.pumpAndSettle();
      expect(find.text('05:00 AM'), findsNothing);
      expect(find.text('Fajr'), findsOneWidget);
      expect(find.byTooltip('Switch to Hourly Timeline'), findsOneWidget);

      await tester.tap(find.byTooltip('Switch to Hourly Timeline'));
      await tester.pumpAndSettle();
      expect(find.text('05:00 AM'), findsOneWidget);
    },
  );
}
