import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/constants/route_paths.dart';
import 'package:material_ui/material_ui.dart';

/// AppBar action button that opens the app Settings screen.
class SettingsActionButton extends StatelessWidget {
  const SettingsActionButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Settings',
      icon: const Icon(Icons.settings_outlined),
      onPressed: () => context.push(CoreRoutes.settings),
    );
  }
}
