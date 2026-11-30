import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:life_tracker/features/auth/data/supabase_auth_repository.dart';
import 'package:life_tracker/features/auth/domain/auth_repository.dart';
import 'package:life_tracker/features/auth/domain/user_profile.dart';

/// Provides the active [AuthRepository]. Override in tests with a fake.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(ref.watch(supabaseClientProvider));
});

/// Ensures the signed-in user's `muhasaba.profiles` row exists and exposes
/// their [UserProfile]. Mounted eagerly by `AuthFeature` inside `AppShell`.
final profileBootstrapProvider = FutureProvider<UserProfile?>((ref) async {
  final user = ref.watch(currentAuthUserProvider);
  if (user == null) return null;
  if (!ref.watch(isSupabaseConfiguredProvider)) return null;
  return ref.watch(authRepositoryProvider).ensureProfile();
});

/// Drives sign-in and sign-out button loading/error states.
class AuthActionController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> signInWithGoogle() async {
    state = const AsyncLoading();
    try {
      final signedIn = await ref
          .read(authRepositoryProvider)
          .signInWithGoogle();
      state = const AsyncData(null);
      return signedIn;
    } catch (error, stackTrace) {
      state = AsyncError(mapErrorToFailure(error), stackTrace);
      return false;
    }
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    try {
      await ref.read(authRepositoryProvider).signOut();
      ref.invalidate(profileBootstrapProvider);
      state = const AsyncData(null);
    } catch (error, stackTrace) {
      state = AsyncError(mapErrorToFailure(error), stackTrace);
    }
  }
}

final authActionControllerProvider =
    AsyncNotifierProvider<AuthActionController, void>(AuthActionController.new);
