import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/daily_tracker/domain/card_template.dart';
import 'package:life_tracker/features/daily_tracker/domain/daily_tracker_use_cases.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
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

  testWidgets('creates a new card from form sheet', (tester) async {
    final repo = FakeDailyCardRepository();

    await tester.pumpWidget(_buildApp(cardRepo: repo));
    await tester.pumpAndSettle();

    expect(find.text('No cards planned'), findsOneWidget);

    await tester.tap(find.text('New card'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'Read Surah Al-Kahf',
    );
    await tester.tap(find.text('Create card'));
    await tester.pumpAndSettle();

    expect(find.text('Read Surah Al-Kahf'), findsOneWidget);
    expect(repo.cards.length, 1);
  });

  testWidgets('copies yesterday plan and adds cards from templates', (
    tester,
  ) async {
    final cardRepo = FakeDailyCardRepository([
      DayCard(
        id: 'y1',
        tagId: 'study',
        cardDate: yesterday,
        title: 'Morning Review',
        status: CardStatus.done,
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

    // Copy yesterday's plan from empty state quick button.
    await tester.tap(find.text('Copy yesterday'));
    await tester.pumpAndSettle();
    expect(find.text('Morning Review'), findsOneWidget);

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
    expect(find.text('0 / 2 done'), findsOneWidget);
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
}
