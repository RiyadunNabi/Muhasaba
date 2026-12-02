import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/features/tags/presentation/providers/tag_providers.dart';
import 'package:life_tracker/features/tags/presentation/screens/tags_screen.dart';
import 'package:life_tracker/shared/data/default_tags_seeder.dart';
import 'package:life_tracker/shared/domain/tag.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_tag_repository.dart';

const _testUser = AuthUser(
  id: 'user-1',
  email: 'riyad@example.com',
  displayName: 'Riyad',
);

Widget _buildTestApp(FakeTagRepository repo, {DefaultTagSeedStore? seedStore}) {
  return ProviderScope(
    retry: (_, _) => null,
    overrides: [
      currentAuthUserProvider.overrideWithValue(_testUser),
      tagRepositoryProvider.overrideWithValue(repo),
      defaultTagSeedStoreProvider.overrideWithValue(
        seedStore ?? InMemoryDefaultTagSeedStore(seededUserIds: {'user-1'}),
      ),
    ],
    child: const MaterialApp(home: TagsScreen()),
  );
}

void main() {
  testWidgets('shows empty state when user has no tags', (tester) async {
    final repo = FakeTagRepository();
    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('No tags yet'), findsOneWidget);
    expect(find.text('Create your first tag'), findsOneWidget);
  });

  testWidgets('sub-tags are collapsed by default and expand on tap', (
    tester,
  ) async {
    final repo = FakeTagRepository(const [
      Tag(id: 'study', name: 'Study', color: '#3B82F6', icon: 'school'),
      Tag(id: 'coding', name: 'Coding', parentId: 'study', icon: 'code'),
      Tag(id: 'algo', name: 'Algorithms', parentId: 'coding'),
    ]);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    // Only top-level tag is visible initially.
    expect(find.text('Study'), findsOneWidget);
    expect(find.text('Coding'), findsNothing);
    expect(find.text('Algorithms'), findsNothing);

    // Tap expand button on Study → Coding appears (still collapsed).
    await tester.tap(find.byTooltip('Expand sub-tags'));
    await tester.pumpAndSettle();

    expect(find.text('Coding'), findsOneWidget);
    expect(find.text('Algorithms'), findsNothing);

    // Tap Coding → Algorithms appears with breadcrumb.
    await tester.tap(find.text('Coding'));
    await tester.pumpAndSettle();

    expect(find.text('Algorithms'), findsOneWidget);
    expect(find.textContaining('Study › Coding'), findsOneWidget);

    // Collapse Study → both nested sub-tags hide again.
    await tester.tap(find.byTooltip('Collapse sub-tags').first);
    await tester.pumpAndSettle();

    expect(find.text('Coding'), findsNothing);
    expect(find.text('Algorithms'), findsNothing);

    // Open New tag sheet and create "Prayer".
    await tester.tap(find.text('New tag'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'Prayer');
    await tester.tap(find.text('Create tag'));
    await tester.pumpAndSettle();

    expect(find.text('Prayer'), findsOneWidget);
    expect(repo.tags.any((t) => t.name == 'Prayer'), isTrue);
  });

  testWidgets('archives tag subtree and toggles archived visibility', (
    tester,
  ) async {
    final repo = FakeTagRepository(const [
      Tag(id: 'study', name: 'Study'),
      Tag(id: 'coding', name: 'Coding', parentId: 'study'),
    ]);

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    // Open popup menu on Study (first tile) and archive it.
    await tester.tap(find.byTooltip('Tag actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();

    // Both Study and Coding are now hidden.
    expect(find.text('No tags yet'), findsOneWidget);

    // Toggle Show archived in AppBar, then expand Study to inspect Coding.
    await tester.tap(find.byTooltip('Show archived'));
    await tester.pumpAndSettle();

    expect(find.text('Study'), findsOneWidget);
    expect(find.text('Coding'), findsNothing);

    await tester.tap(find.byTooltip('Expand sub-tags'));
    await tester.pumpAndSettle();

    expect(find.text('Coding'), findsOneWidget);
    expect(find.text('Archived'), findsNWidgets(2));
  });

  testWidgets('shows offline error view and recovers on Retry', (tester) async {
    final repo = FakeTagRepository(const [Tag(id: 'p', name: 'Prayer')])
      ..failWith = const NetworkFailure();

    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('You appear to be offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    // Restore network and tap Retry.
    repo.failWith = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Prayer'), findsOneWidget);
  });

  testWidgets('adds all default tags from empty state in one tap', (
    tester,
  ) async {
    final repo = FakeTagRepository();
    await tester.pumpWidget(_buildTestApp(repo));
    await tester.pumpAndSettle();

    expect(find.text('Add default tags'), findsOneWidget);
    await tester.tap(find.text('Add default tags'));
    await tester.pumpAndSettle();

    final names = repo.tags.map((t) => t.name).toSet();
    expect(
      names,
      containsAll(['Study', 'Sleeping', 'Eating', 'Power Nap', 'Prayer']),
    );
  });

  testWidgets(
    'automatically seeds missing default tags once without manual click',
    (tester) async {
      // Simulate an existing user who already has "Prayer" but hasn't had
      // starter tags auto-seeded yet.
      final repo = FakeTagRepository(const [
        Tag(id: 'existing-prayer', name: 'Prayer', color: '#10B981'),
      ]);
      final seedStore = InMemoryDefaultTagSeedStore();

      await tester.pumpWidget(_buildTestApp(repo, seedStore: seedStore));
      await tester.pumpAndSettle();

      // Default tags are immediately present with zero button clicks.
      final names = repo.tags.map((t) => t.name).toSet();
      expect(
        names,
        containsAll([
          'Study',
          'Sleeping',
          'Power Nap',
          'Eating',
          'Breakfast',
          'Prayer',
          'Exercise',
          'Work',
          'Quran',
          'Family',
          'Break',
          'Commute',
          'Personal Care',
        ]),
      );
      // Existing Prayer tag was not duplicated.
      expect(repo.tags.where((t) => t.name == 'Prayer').length, 1);

      // Deleting "Commute" and reloading must NOT re-add it.
      final commute = repo.tags.firstWhere((t) => t.name == 'Commute');
      await repo.deleteTag(commute.id);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_buildTestApp(repo, seedStore: seedStore));
      await tester.pumpAndSettle();

      expect(repo.tags.any((t) => t.name == 'Commute'), isFalse);
    },
  );
}
