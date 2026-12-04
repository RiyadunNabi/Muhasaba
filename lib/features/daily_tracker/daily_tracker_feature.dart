import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/features/daily_tracker/presentation/screens/clock_screen.dart';
import 'package:life_tracker/features/daily_tracker/presentation/screens/daily_tracker_screen.dart';
import 'package:life_tracker/features/daily_tracker/presentation/screens/templates_screen.dart';
import 'package:life_tracker/features/daily_tracker/presentation/widgets/templates_sheets.dart';
import 'package:material_ui/material_ui.dart';

/// Daily card planner feature module (M2).
class DailyTrackerFeature extends AppFeature {
  const DailyTrackerFeature();

  static const path = '/today';

  @override
  String get id => 'daily_tracker';

  @override
  FeatureNavItem get navItem => const FeatureNavItem(
    label: 'Daily',
    icon: Icons.calendar_today_outlined,
    selectedIcon: Icons.calendar_today_rounded,
    path: path,
  );

  @override
  FeatureSettingsEntry get settingsEntry => const FeatureSettingsEntry(
    title: 'Card templates',
    subtitle: 'Reusable cards for quick daily planning',
    icon: Icons.bookmarks_outlined,
    path: templatesRoutePath,
  );

  @override
  List<RouteBase> get shellRoutes => [
    GoRoute(
      path: path,
      builder: (context, state) => const DailyTrackerScreen(),
    ),
  ];

  @override
  List<RouteBase> get routes => [
    GoRoute(
      path: templatesRoutePath,
      builder: (context, state) => const TemplatesScreen(),
    ),
  ];
}

/// Dedicated bottom-navigation tab for the full-size 24-hour visual clock
/// placed directly beside [DailyTrackerFeature].
class DailyClockFeature extends AppFeature {
  const DailyClockFeature();

  static const path = '/clock';

  @override
  String get id => 'daily_clock';

  @override
  FeatureNavItem get navItem => const FeatureNavItem(
    label: 'Clock',
    icon: Icons.donut_large_outlined,
    selectedIcon: Icons.donut_large_rounded,
    path: path,
  );

  @override
  List<RouteBase> get shellRoutes => [
    GoRoute(path: path, builder: (context, state) => const ClockScreen()),
  ];
}
