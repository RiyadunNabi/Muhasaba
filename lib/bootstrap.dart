import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/app/app.dart';
import 'package:life_tracker/app/feature_registry.dart';
import 'package:life_tracker/core/constants/env_config.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/core/utils/app_provider_observer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Initializes external services and mounts the app inside a [ProviderScope].
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (EnvConfig.isSupabaseConfigured) {
    await Supabase.initialize(
      url: EnvConfig.supabaseUrl,
      publishableKey: EnvConfig.supabasePublishableKey,
      postgrestOptions: const PostgrestClientOptions(
        schema: EnvConfig.supabaseSchema,
      ),
    );
  }

  runApp(
    ProviderScope(
      observers: const [AppProviderObserver()],
      overrides: [appFeaturesProvider.overrideWithValue(featureRegistry)],
      // Online-only app: surface failures immediately with an explicit Retry UI
      // instead of silently backing off in the background.
      retry: (_, _) => null,
      child: const MuhasabaApp(),
    ),
  );
}
