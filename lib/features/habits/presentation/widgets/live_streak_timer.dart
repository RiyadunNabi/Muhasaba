import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Displays a live ticking abstinence timer computed locally from [startAt]
/// (spec §4.4 & §6.5 — zero extra network calls).
class LiveStreakTimer extends StatefulWidget {
  const LiveStreakTimer({
    super.key,
    required this.startAt,
    this.compact = false,
  });

  final DateTime startAt;
  final bool compact;

  @override
  State<LiveStreakTimer> createState() => _LiveStreakTimerState();
}

class _LiveStreakTimerState extends State<LiveStreakTimer> {
  Timer? _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final diff = _now.difference(widget.startAt);
    final safe = diff.isNegative ? Duration.zero : diff;
    final days = safe.inDays;
    final hours = safe.inHours.remainder(24);
    final minutes = safe.inMinutes.remainder(60);
    final seconds = safe.inSeconds.remainder(60);

    String two(int n) => n.toString().padLeft(2, '0');
    final theme = Theme.of(context);

    if (widget.compact) {
      return Text(
        '${days}d ${two(hours)}h ${two(minutes)}m ${two(seconds)}s',
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: theme.colorScheme.primary,
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _TimeUnitBox(value: '$days', label: 'DAYS'),
        _TimeUnitBox(value: two(hours), label: 'HRS'),
        _TimeUnitBox(value: two(minutes), label: 'MIN'),
        _TimeUnitBox(value: two(seconds), label: 'SEC'),
      ],
    );
  }
}

class _TimeUnitBox extends StatelessWidget {
  const _TimeUnitBox({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 64),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}
