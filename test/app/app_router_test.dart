import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_tracker/app/app.dart';
import 'package:life_tracker/app/feature_registry.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/auth/domain/auth_repository.dart';
import 'package:life_tracker/features/auth/domain/user_profile.dart';
import 'package:life_tracker/features/auth/presentation/providers/auth_providers.dart';
import 'package:life_tracker/features/daily_tracker/presentation/providers/daily_tracker_providers.dart';
import 'package:life_tracker/features/tags/presentation/providers/tag_providers.dart';
import 'package:life_tracker/shared/data/default_tags_seeder.dart';
import 'package:life_tracker/shared/data/tag_catalog_provider.dart';

import '../helpers/fake_daily_tracker_repositories.dart';
import '../helpers/fake_tag_repository.dart';

class _FakeAuthRepository implements AuthRepository {
  int ensureProfileCalls = 0;

  @override
  Future<UserProfile> ensureProfile() async {
    ensureProfileCalls++;
    return const UserProfile(
      id: 'user-1',
      displayName: 'Riyad',
      timezone: 'Asia/Dhaka',
    );
  }

  @override
  Future<bool> signInWithGoogle() async => true;

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets('unauthenticated user is redirected to LoginScreen', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appFeaturesProvider.overrideWithValue(featureRegistry),
          isSupabaseConfiguredProvider.overrideWithValue(true),
          currentAuthUserProvider.overrideWithValue(null),
        ],
        child: const MuhasabaApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Muhasaba'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('authenticated user sees all feature tabs and Settings', (
    tester,
  ) async {
    final authRepo = _FakeAuthRepository();
    final tagRepo = FakeTagRepository();

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appFeaturesProvider.overrideWithValue(featureRegistry),
          isSupabaseConfiguredProvider.overrideWithValue(true),
          currentAuthUserProvider.overrideWithValue(
            const AuthUser(
              id: 'user-1',
              email: 'riyad@example.com',
              displayName: 'Riyad',
            ),
          ),
          authRepositoryProvider.overrideWithValue(authRepo),
          tagRepositoryProvider.overrideWithValue(tagRepo),
          defaultTagSeedStoreProvider.overrideWithValue(
            InMemoryDefaultTagSeedStore(),
          ),
          tagCatalogProvider.overrideWith((ref) async => const []),
          dailyCardRepositoryProvider.overrideWithValue(
            FakeDailyCardRepository(),
          ),
          cardTemplateRepositoryProvider.overrideWithValue(
            FakeCardTemplateRepository(),
          ),
        ],
        child: const MuhasabaApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Profile bootstrap ran eagerly on entering the shell.
    expect(authRepo.ensureProfileCalls, 1);

    // Bottom navigation renders all 5 registered feature tabs.
    expect(find.text('Today'), findsWidgets);
    expect(find.text('Tags'), findsOneWidget);
    expect(find.text('Prayer'), findsOneWidget);
    expect(find.text('Habits'), findsOneWidget);
    expect(find.text('Stats'), findsOneWidget);

    // Navigate to Tags tab — default starter tags are auto-seeded immediately.
    await tester.tap(find.text('Tags'));
    await tester.pumpAndSettle();
    expect(find.text('Eating'), findsOneWidget);
    expect(find.text('Power Nap'), findsOneWidget);

    // Open Settings → verifies dynamically registered feature entries.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
    expect(find.text('Card templates'), findsOneWidget);
    expect(find.text('Prayer times'), findsOneWidget);

    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(find.text('riyad@example.com'), findsOneWidget);
    expect(find.text('Asia/Dhaka'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
  });
}
