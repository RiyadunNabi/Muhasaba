import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:life_tracker/app/router/app_shell.dart';
import 'package:life_tracker/app/router/settings_screen.dart';
import 'package:life_tracker/core/constants/route_paths.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:material_ui/material_ui.dart';

/// Bridges Riverpod auth state updates to GoRouter's [Listenable] refresh hook.
class _AuthRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

/// Application router assembled dynamically from [appFeaturesProvider].
///
/// Guards every route behind [currentAuthUserProvider] except [CoreRoutes.login].
final appRouterProvider = Provider<GoRouter>((ref) {
  final features = ref.watch(appFeaturesProvider);
  final refreshNotifier = _AuthRefreshNotifier();
  ref.listen<AuthUser?>(currentAuthUserProvider, (_, _) {
    refreshNotifier.refresh();
  });

  final navFeatures = [
    for (final feature in features)
      if (feature.navItem != null) feature,
  ];
  final navItems = [for (final f in navFeatures) f.navItem!];
  final eagerProviders = [for (final f in features) ...f.eagerProviders];
  final initialHomePath = navItems.isNotEmpty
      ? navItems.first.path
      : CoreRoutes.settings;

  final router = GoRouter(
    initialLocation: initialHomePath,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final isSignedIn = ref.read(currentAuthUserProvider) != null;
      final onLoginRoute = state.matchedLocation == CoreRoutes.login;

      if (!isSignedIn && !onLoginRoute) return CoreRoutes.login;
      if (isSignedIn && onLoginRoute) return initialHomePath;
      return null;
    },
    routes: [
      for (final feature in features) ...feature.routes,
      GoRoute(
        path: CoreRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
      if (navFeatures.isNotEmpty)
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => AppShell(
            navigationShell: navigationShell,
            navItems: navItems,
            eagerProviders: eagerProviders,
          ),
          branches: [
            for (final feature in navFeatures)
              StatefulShellBranch(routes: feature.shellRoutes),
          ],
        ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });

  return router;
});
