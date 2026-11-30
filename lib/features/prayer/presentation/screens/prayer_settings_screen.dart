import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/features/prayer/domain/prayer_settings.dart';
import 'package:life_tracker/features/prayer/domain/prayer_time_calculator.dart';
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
  bool _initialized = false;
  late String _mode;
  late Map<PrayerName, ClockTime> _manualTimes;
  late int _durationMin;
  late PrayerCalcMethod _method;
  late AsrMadhab _madhab;
  late final TextEditingController _latController;
  late final TextEditingController _lngController;

  bool _locating = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _latController = TextEditingController();
    _lngController = TextEditingController();
  }

  @override
  void dispose() {
    _latController.dispose();
    _lngController.dispose();
    super.dispose();
  }

  void _syncFrom(PrayerSettings settings) {
    if (_initialized) return;
    _initialized = true;
    _mode = settings.mode;
    _manualTimes = Map<PrayerName, ClockTime>.from(settings.times);
    _durationMin = settings.defaultDurationMin;
    final calc = PrayerCalcConfig.parse(settings.calcMethod);
    _method = calc.method;
    _madhab = calc.madhab;
    if (settings.latitude != null) {
      _latController.text = settings.latitude!.toStringAsFixed(4);
    }
    if (settings.longitude != null) {
      _lngController.text = settings.longitude!.toStringAsFixed(4);
    }
  }

  double? get _parsedLat => double.tryParse(_latController.text.trim());
  double? get _parsedLng => double.tryParse(_lngController.text.trim());

  CalculatedPrayerSchedule? _autoPreview() {
    final lat = _parsedLat;
    final lng = _parsedLng;
    if (lat == null ||
        lng == null ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      return null;
    }
    return PrayerTimeCalculator.calculateSchedule(
      date: DateTime.now(),
      latitude: lat,
      longitude: lng,
      config: PrayerCalcConfig(method: _method, madhab: _madhab),
    );
  }

  Future<void> _detectLocation() async {
    setState(() => _locating = true);
    try {
      final coords = await ref
          .read(locationServiceProvider)
          .getCurrentCoordinates();
      if (!mounted) return;
      setState(() {
        _latController.text = coords.latitude.toStringAsFixed(4);
        _lngController.text = coords.longitude.toStringAsFixed(4);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Location detected (${coords.latitude.toStringAsFixed(2)}, '
            '${coords.longitude.toStringAsFixed(2)})',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(mapErrorToFailure(e).message)));
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _applyCity(PrayerCityPreset city) {
    setState(() {
      _latController.text = city.latitude.toStringAsFixed(4);
      _lngController.text = city.longitude.toStringAsFixed(4);
      _method = city.defaultMethod;
      _madhab = city.defaultMadhab;
    });
  }

  Future<void> _pickManualTime(PrayerName prayer) async {
    final current = _manualTimes[prayer]!;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _manualTimes[prayer] = ClockTime(
        hour: picked.hour,
        minute: picked.minute,
      );
    });
  }

  Future<void> _save(PrayerSettings original) async {
    setState(() => _saving = true);
    try {
      final calcWire = PrayerCalcConfig(
        method: _method,
        madhab: _madhab,
      ).toWire();
      final updated = original.copyWith(
        mode: _mode,
        // Preserve the user's preferred performing / manual times even when
        // Auto mode calculates astronomical waqt windows dynamically.
        times: Map<PrayerName, ClockTime>.from(_manualTimes),
        defaultDurationMin: _durationMin,
        latitude: () => _parsedLat,
        longitude: () => _parsedLng,
        calcMethod: () => calcWire,
      );
      await ref.read(prayerSettingsControllerProvider.notifier).save(updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _mode == 'auto'
                  ? 'Auto prayer times saved'
                  : 'Manual prayer times saved',
            ),
          ),
        );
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

    final savedSettings = settingsAsync.value;

    return Scaffold(
      appBar: AppBar(title: const Text('Prayer times')),
      bottomNavigationBar: savedSettings == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: _saving ? null : () => _save(savedSettings),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Saving…' : 'Save prayer settings'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
      body: settingsAsync.when(
        loading: () => const LoadingView(label: 'Loading prayer times…'),
        error: (error, _) => ErrorRetryView(
          error: error,
          onRetry: () =>
              ref.read(prayerSettingsControllerProvider.notifier).refresh(),
        ),
        data: (settings) {
          _syncFrom(settings);
          final autoPreview = _mode == 'auto' ? _autoPreview() : null;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'auto',
                    icon: Icon(Icons.my_location_rounded),
                    label: Text('Auto (Location)'),
                  ),
                  ButtonSegment(
                    value: 'manual',
                    icon: Icon(Icons.tune_rounded),
                    label: Text('Manual'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: _saving
                    ? null
                    : (next) => setState(() => _mode = next.first),
              ),
              const SizedBox(height: 16),
              if (_mode == 'auto') ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Location', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          onPressed: _locating || _saving
                              ? null
                              : _detectLocation,
                          icon: _locating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.gps_fixed_rounded),
                          label: Text(
                            _locating
                                ? 'Detecting location…'
                                : 'Use my current location (GPS)',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Or pick a city',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final city in PrayerCityPreset.presets)
                              ActionChip(
                                label: Text(city.name),
                                visualDensity: VisualDensity.compact,
                                onPressed: _saving
                                    ? null
                                    : () => _applyCity(city),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _latController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      signed: true,
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'Latitude',
                                  hintText: '23.8103',
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _lngController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      signed: true,
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'Longitude',
                                  hintText: '90.4125',
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Calculation convention',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<PrayerCalcMethod>(
                          initialValue: _method,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Calculation method',
                          ),
                          items: [
                            for (final m in PrayerCalcMethod.values)
                              DropdownMenuItem(
                                value: m,
                                child: Text(
                                  m.displayName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (m) {
                                  if (m != null) setState(() => _method = m);
                                },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<AsrMadhab>(
                          initialValue: _madhab,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Asr juristic school (Madhab)',
                          ),
                          items: [
                            for (final m in AsrMadhab.values)
                              DropdownMenuItem(
                                value: m,
                                child: Text(
                                  m.displayName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (m) {
                                  if (m != null) setState(() => _madhab = m);
                                },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                "Today's calculated waqt times",
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            if (autoPreview != null)
                              Text(
                                'Sunrise ${autoPreview.sunrise.to12HourString()}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (autoPreview == null)
                          Text(
                            'Tap "Use my current location" or pick a city above '
                            'to preview today\'s prayer times.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          )
                        else
                          for (
                            var i = 0;
                            i < PrayerName.values.length;
                            i++
                          ) ...[
                            if (i > 0) const Divider(height: 1),
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.mosque_outlined,
                                size: 20,
                              ),
                              title: Text(PrayerName.values[i].displayName),
                              trailing: Text(
                                autoPreview.windows[PrayerName.values[i]]!
                                    .format12Hour(),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                      ],
                    ),
                  ),
                ),
              ] else ...[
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
                                : () => _pickManualTime(PrayerName.values[i]),
                            child: Text(
                              _manualTimes[PrayerName.values[i]]!
                                  .to12HourString(),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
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
                        value: _durationMin.toDouble(),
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
            ],
          );
        },
      ),
    );
  }
}
