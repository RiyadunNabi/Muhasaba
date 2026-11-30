import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/network/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lightweight authenticated identity exposed across the app without coupling
/// the shell or features to `features/auth`.
class AuthUser {
  const AuthUser({
    required this.id,
    this.email,
    this.displayName,
    this.avatarUrl,
  });

  final String id;
  final String? email;
  final String? displayName;
  final String? avatarUrl;

  @override
  bool operator ==(Object other) =>
      other is AuthUser &&
      other.id == id &&
      other.email == email &&
      other.displayName == displayName &&
      other.avatarUrl == avatarUrl;

  @override
  int get hashCode => Object.hash(id, email, displayName, avatarUrl);
}

AuthUser? _fromSupabaseUser(User? user) {
  if (user == null) return null;
  final meta = user.userMetadata;
  final name =
      (meta?['full_name'] as String?) ??
      (meta?['name'] as String?) ??
      user.email?.split('@').first;
  final avatar =
      (meta?['avatar_url'] as String?) ?? (meta?['picture'] as String?);
  return AuthUser(
    id: user.id,
    email: user.email,
    displayName: name,
    avatarUrl: avatar,
  );
}

/// Live stream of authentication session changes from Supabase.
final authSessionStreamProvider = StreamProvider<AuthUser?>((ref) async* {
  if (!ref.watch(isSupabaseConfiguredProvider)) {
    yield null;
    return;
  }
  final client = ref.watch(supabaseClientProvider);
  yield _fromSupabaseUser(client.auth.currentUser);
  await for (final event in client.auth.onAuthStateChange) {
    yield _fromSupabaseUser(event.session?.user);
  }
});

/// Current signed-in user, available synchronously without first-frame flicker.
///
/// Override this provider in tests to simulate signed-in / signed-out states.
final currentAuthUserProvider = Provider<AuthUser?>((ref) {
  final asyncUser = ref.watch(authSessionStreamProvider);
  return asyncUser.when(
    data: (user) => user,
    loading: () {
      if (!ref.watch(isSupabaseConfiguredProvider)) return null;
      return _fromSupabaseUser(
        ref.watch(supabaseClientProvider).auth.currentUser,
      );
    },
    error: (_, _) => null,
  );
});
