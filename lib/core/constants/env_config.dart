/// Compile-time configuration injected via `--dart-define` or
/// `--dart-define-from-file=env.json`.
///
/// Secrets are never committed to source control. See `env.example.json`.
abstract final class EnvConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// Accepts either the newer `SUPABASE_PUBLISHABLE_KEY` or the legacy
  /// `SUPABASE_ANON_KEY` define.
  static const _publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static String get supabasePublishableKey =>
      _publishableKey.isNotEmpty ? _publishableKey : _anonKey;

  static const googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );

  /// Dedicated PostgreSQL schema inside the shared Supabase project
  /// (see docs/adr/0002-shared-project-schema-per-app.md).
  static const supabaseSchema = 'muhasaba';

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  static bool get isGoogleSignInConfigured => googleWebClientId.isNotEmpty;
}
