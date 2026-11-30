import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/features/tags/presentation/screens/tags_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Customizable tags and nested sub-tags feature module (M1).
class TagsFeature extends AppFeature {
  const TagsFeature();

  static const path = '/tags';

  @override
  String get id => 'tags';

  @override
  FeatureNavItem get navItem => const FeatureNavItem(
    label: 'Tags',
    icon: Icons.label_outline,
    selectedIcon: Icons.label,
    path: path,
  );

  @override
  List<RouteBase> get shellRoutes => [
    GoRoute(path: path, builder: (context, state) => const TagsScreen()),
  ];
}
