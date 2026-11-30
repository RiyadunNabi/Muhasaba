import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/features/stats/presentation/screens/stats_screen.dart';
import 'package:material_ui/material_ui.dart';

/// General statistics feature module (skeleton in M0; full UI in M6).
class StatsFeature extends AppFeature {
  const StatsFeature();

  static const path = '/stats';

  @override
  String get id => 'stats';

  @override
  FeatureNavItem get navItem => const FeatureNavItem(
    label: 'Stats',
    icon: Icons.bar_chart_outlined,
    selectedIcon: Icons.bar_chart,
    path: path,
  );

  @override
  List<RouteBase> get shellRoutes => [
    GoRoute(path: path, builder: (context, state) => const StatsScreen()),
  ];
}
