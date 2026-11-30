import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/network/auth_session.dart';
import 'package:life_tracker/features/auth/presentation/providers/auth_providers.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:material_ui/material_ui.dart';

class AccountSettingsScreen extends ConsumerWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentAuthUserProvider);
    final profileAsync = ref.watch(profileBootstrapProvider);
    final actionState = ref.watch(authActionControllerProvider);
    final theme = Theme.of(context);

    ref.listen<AsyncValue<void>>(authActionControllerProvider, (_, next) {
      if (next.hasError && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(mapErrorToFailure(next.error!).message)),
        );
      }
    });

    final displayName =
        profileAsync.value?.displayName ??
        user?.displayName ??
        'Signed-in user';
    final initials = displayName.trim().isNotEmpty
        ? displayName.trim().substring(0, 1).toUpperCase()
        : '?';

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundImage: user?.avatarUrl != null
                        ? NetworkImage(user!.avatarUrl!)
                        : null,
                    child: user?.avatarUrl == null ? Text(initials) : null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(displayName, style: theme.textTheme.titleMedium),
                        if (user?.email != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            user!.email!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          profileAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: LoadingView(label: 'Loading profile…'),
            ),
            error: (error, _) => ErrorRetryView(
              error: error,
              onRetry: () => ref.invalidate(profileBootstrapProvider),
            ),
            data: (profile) {
              if (profile == null) return const SizedBox.shrink();
              return Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.public_outlined),
                      title: const Text('Timezone'),
                      subtitle: Text(profile.timezone),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.view_agenda_outlined),
                      title: const Text('Preferred day view'),
                      subtitle: Text(profile.preferredDayView),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: actionState.isLoading
                ? null
                : () => _confirmSignOut(context, ref),
            icon: Icon(Icons.logout, color: theme.colorScheme.error),
            label: Text(
              actionState.isLoading ? 'Signing out…' : 'Sign out',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(color: theme.colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your data stays safe in the cloud. You can sign back in with Google '
          'anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authActionControllerProvider.notifier).signOut();
    }
  }
}
