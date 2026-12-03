import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/constants/route_paths.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/features/tags/presentation/screens/tags_screen.dart';

/// Customizable tags and nested sub-tags feature module (M1).
///
/// Accessed from the Daily screen header (and direct route `/tags`) rather
/// than occupying a bottom navigation tab.
class TagsFeature extends AppFeature {
  const TagsFeature();

  static const path = CoreRoutes.tags;

  @override
  String get id => 'tags';

  @override
  List<RouteBase> get routes => [
    GoRoute(path: path, builder: (context, state) => const TagsScreen()),
  ];
}
