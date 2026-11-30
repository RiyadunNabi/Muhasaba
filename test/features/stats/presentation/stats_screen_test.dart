import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/features/stats/domain/stats_repository.dart';
import 'package:life_tracker/features/stats/presentation/providers/stats_providers.dart';
import 'package:life_tracker/features/stats/presentation/screens/stats_screen.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:material_ui/material_ui.dart';

class _FakeStatsRepo implements StatsRepository {
  _FakeStatsRepo(this.cards);
  final List<DayCard> cards;

  @override
  Future<List<DayCard>> fetchCardsInRange({
    required DateTime startDate,
    required DateTime endDate,
  }) async => cards;
}

void main() {
  testWidgets('StatsScreen shows completion rate and expandable sub-tag time', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final cards = [
      DayCard(
        id: '1',
        tagId: 'coding',
        cardDate: today,
        title: 'Build Muhasaba',
        startTime: const ClockTime(hour: 9, minute: 0),
        endTime: const ClockTime(hour: 11, minute: 0),
        status: CardStatus.done,
      ),
      DayCard(id: '2', tagId: 'study', cardDate: today, title: 'Read notes'),
    ];
    const tags = [
      Tag(id: 'study', name: 'Study', color: '#3B82F6'),
      Tag(id: 'coding', name: 'Coding', parentId: 'study'),
    ];

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          currentAuthUserProvider.overrideWithValue(const AuthUser(id: 'u1')),
          tagCatalogProvider.overrideWith((ref) async => tags),
          statsRepositoryProvider.overrideWithValue(_FakeStatsRepo(cards)),
        ],
        child: const MaterialApp(home: StatsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Card completion rate'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Study'), findsOneWidget);
    // Nested sub-tag breakdown starts collapsed until tapped.
    expect(find.text('Coding'), findsNothing);

    await tester.ensureVisible(find.text('Study'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();

    expect(find.text('Coding'), findsOneWidget);
  });
}
