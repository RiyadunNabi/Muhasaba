import 'package:life_tracker/features/auth/domain/user_profile.dart';

/// Contract for user authentication and profile initialization.
abstract interface class AuthRepository {
  /// Launches the Google Sign-In flow and establishes a Supabase session.
  ///
  /// Returns `true` when sign-in succeeds, or `false` if the user dismissed
  /// the account picker. Throws a `Failure` on error.
  Future<bool> signInWithGoogle();

  /// Signs out from Supabase and the native Google Sign-In session.
  Future<void> signOut();

  /// Creates the signed-in user's `muhasaba.profiles` row if it does not yet
  /// exist, then returns the profile.
  Future<UserProfile> ensureProfile();
}
