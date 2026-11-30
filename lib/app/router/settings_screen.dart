import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:life_tracker/app/app_config.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:material_ui/material_ui.dart';

/// Settings hub assembled dynamically from every registered feature's
/// [AppFeature.settingsEntry].
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = [
      for (final feature in ref.watch(appFeaturesProvider))
        if (feature.settingsEntry != null) feature.settingsEntry!,
    ];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No settings available.'),
            )
          else
            for (final entry in entries)
              ListTile(
                leading: Icon(entry.icon),
                title: Text(entry.title),
                subtitle: entry.subtitle != null ? Text(entry.subtitle!) : null,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(entry.path),
              ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              '${AppConfig.appName} • Online-only',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
