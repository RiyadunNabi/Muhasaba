import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/app/app_config.dart';
import 'package:life_tracker/app/router/app_router.dart';
import 'package:life_tracker/app/theme/app_theme.dart';
import 'package:life_tracker/app/theme/theme_mode_provider.dart';
import 'package:material_ui/material_ui.dart';

class MuhasabaApp extends ConsumerWidget {
  const MuhasabaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
