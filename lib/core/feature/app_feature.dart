import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom-navigation tab contributed by a feature.
class FeatureNavItem {
  const FeatureNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.path,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String path;
}

/// Entry shown on the app's Settings screen, contributed by a feature.
class FeatureSettingsEntry {
  const FeatureSettingsEntry({
    required this.title,
    required this.icon,
    required this.path,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final String path;
}

/// Plugin contract every feature module implements (see ADR-0003).
///
/// The app shell loops over [appFeaturesProvider] without importing any
/// concrete feature. Adding a feature = adding a folder + one line in
/// `app/feature_registry.dart`.
abstract class AppFeature {
  const AppFeature();

  /// Unique stable identifier (e.g. `'daily_tracker'`, `'tags'`).
  String get id;

  /// Optional bottom-navigation tab. When non-null, [shellRoutes] are mounted
  /// as a stateful branch inside the main navigation shell.
  FeatureNavItem? get navItem => null;

  /// Optional entry listed on the Settings screen.
  FeatureSettingsEntry? get settingsEntry => null;

  /// Routes hosted inside this feature's bottom-navigation tab branch.
  /// Required when [navItem] is non-null.
  List<RouteBase> get shellRoutes => const [];

  /// Top-level routes outside the bottom-navigation shell (e.g. `/login`,
  /// `/settings/account`, or full-screen detail routes).
  List<RouteBase> get routes => const [];

  /// Providers to keep active while the user is signed in and the main shell
  /// is mounted (e.g. profile bootstrap on login).
  List<ProviderListenable<Object?>> get eagerProviders => const [];
}

/// Registered app features, overridden in `bootstrap.dart` with
/// `featureRegistry`.
final appFeaturesProvider = Provider<List<AppFeature>>((ref) => const []);
