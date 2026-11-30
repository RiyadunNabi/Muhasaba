import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/features/prayer/presentation/screens/prayer_screen.dart';
import 'package:life_tracker/features/prayer/presentation/screens/prayer_settings_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Prayer times & statistics feature module (M4).
class PrayerFeature extends AppFeature {
  const PrayerFeature();

  static const path = '/prayer';

  @override
  String get id => 'prayer';

  @override
  FeatureNavItem get navItem => const FeatureNavItem(
    label: 'Prayer',
    icon: Icons.mosque_outlined,
    selectedIcon: Icons.mosque,
    path: path,
  );

  @override
  FeatureSettingsEntry get settingsEntry => const FeatureSettingsEntry(
    title: 'Prayer times',
    subtitle: 'Auto (location) or manual schedule & duration',
    icon: Icons.mosque_outlined,
    path: prayerSettingsRoutePath,
  );

  @override
  List<RouteBase> get shellRoutes => [
    GoRoute(path: path, builder: (context, state) => const PrayerScreen()),
  ];

  @override
  List<RouteBase> get routes => [
    GoRoute(
      path: prayerSettingsRoutePath,
      builder: (context, state) => const PrayerSettingsScreen(),
    ),
  ];
}
