import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:material_ui/material_ui.dart';

/// Main authenticated scaffold hosting the bottom navigation bar built
/// dynamically from registered [AppFeature]s.
class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
    required this.navItems,
    required this.eagerProviders,
  });

  final StatefulNavigationShell navigationShell;
  final List<FeatureNavItem> navItems;
  final List<ProviderListenable<Object?>> eagerProviders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep session-scoped feature providers active while signed in.
    for (final provider in eagerProviders) {
      ref.watch(provider);
    }

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: [
          for (final item in navItems)
            NavigationDestination(
              icon: Icon(item.icon),
              selectedIcon: Icon(item.selectedIcon),
              label: item.label,
            ),
        ],
      ),
    );
  }
}
