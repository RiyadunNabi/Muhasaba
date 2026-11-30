import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/constants/env_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Whether Supabase credentials were provided at build/run time.
///
/// Overridden in tests when needed.
final isSupabaseConfiguredProvider = Provider<bool>(
  (ref) => EnvConfig.isSupabaseConfigured,
);

/// Single shared [SupabaseClient] configured for the `muhasaba` schema.
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);
