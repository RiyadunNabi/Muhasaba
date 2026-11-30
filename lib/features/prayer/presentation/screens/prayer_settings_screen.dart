import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_provider.dart';
import 'package:life_tracker/features/prayer/presentation/providers/prayer_providers.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:life_tracker/shared/widgets/async_state_view.dart';
import 'package:material_ui/material_ui.dart';

const prayerSettingsRoutePath = '/settings/prayer';

class PrayerSettingsScreen extends ConsumerStatefulWidget {
  const PrayerSettingsScreen({super.key});

  @override
  ConsumerState<PrayerSettingsScreen> createState() =>
      _PrayerSettingsScreenState();
}

class _PrayerSettingsScreenState extends ConsumerState<PrayerSettingsScreen> {
  Map<PrayerName, ClockTime>? _times;
  int? _durationMin;
  bool _saving = false;

  void _syncFrom(PrayerSettings settings) {
    _times ??= Map<PrayerName, ClockTime>.from(settings.times);
    _durationMin ??= settings.defaultDurationMin;
  }

  Future<void> _pickPrayerTime(PrayerName prayer) async {
    final current = _times![prayer]!;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _times![prayer] = ClockTime(hour: picked.hour, minute: picked.minute);
    });
  }

  Future<void> _save(PrayerSettings original) async {
    setState(() => _saving = true);
    try {
      await ref
          .read(prayerSettingsControllerProvider.notifier)
          .save(
            original.copyWith(
              times: Map<PrayerName, ClockTime>.from(_times!),
              defaultDurationMin: _durationMin,
            ),
          );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Prayer times saved')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(prayerSettingsControllerProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Prayer times')),
      body: settingsAsync.when(
        loading: () => const LoadingView(label: 'Loading prayer times…'),
        error: (error, _) => ErrorRetryView(
          error: error,
          onRetry: () =>
              ref.read(prayerSettingsControllerProvider.notifier).refresh(),
        ),
        data: (settings) {
          _syncFrom(settings);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: theme.colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(
                        Icons.schedule_outlined,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Manual mode is active. Set your local prayer times '
                          'below; automatic location-based calculation will '
                          'plug into this setting later.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < PrayerName.values.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.mosque_outlined),
                        title: Text(PrayerName.values[i].displayName),
                        trailing: FilledButton.tonal(
                          onPressed: _saving
                              ? null
                              : () => _pickPrayerTime(PrayerName.values[i]),
                          child: Text(
                            _times![PrayerName.values[i]]!.to12HourString(),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Default card duration',
                            style: theme.textTheme.titleSmall,
                          ),
                          const Spacer(),
                          Text(
                            '$_durationMin min',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _durationMin!.toDouble(),
                        min: 5,
                        max: 60,
                        divisions: 11,
                        label: '$_durationMin min',
                        onChanged: _saving
                            ? null
                            : (v) => setState(() => _durationMin = v.round()),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving ? null : () => _save(settings),
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Saving…' : 'Save prayer times'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
