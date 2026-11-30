import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/features/habits/presentation/screens/habit_detail_screen.dart';
import 'package:life_tracker/features/habits/presentation/screens/habits_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Quit-bad-habits tracker feature module (M5).
class HabitsFeature extends AppFeature {
  const HabitsFeature();

  static const path = '/habits';

  @override
  String get id => 'habits';

  @override
  FeatureNavItem get navItem => const FeatureNavItem(
    label: 'Habits',
    icon: Icons.timer_outlined,
    selectedIcon: Icons.timer,
    path: path,
  );

  @override
  List<RouteBase> get shellRoutes => [
    GoRoute(path: path, builder: (context, state) => const HabitsScreen()),
  ];

  @override
  List<RouteBase> get routes => [
    GoRoute(
      path: '$path/:id',
      builder: (context, state) =>
          HabitDetailScreen(habitId: state.pathParameters['id']!),
    ),
  ];
}
