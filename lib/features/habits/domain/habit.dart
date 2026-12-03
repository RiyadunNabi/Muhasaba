/// A bad habit the user is abstaining from (`muhasaba.habits`).
class Habit {
  const Habit({
    required this.id,
    required this.name,
    required this.currentStartAt,
    this.isArchived = false,
    this.updatedAt,
  });

  final String id;
  final String name;
  final DateTime currentStartAt;
  final bool isArchived;
  final DateTime? updatedAt;

  Habit copyWith({String? name, DateTime? currentStartAt, bool? isArchived}) {
    return Habit(
      id: id,
      name: name ?? this.name,
      currentStartAt: currentStartAt ?? this.currentStartAt,
      isArchived: isArchived ?? this.isArchived,
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Habit &&
      other.id == id &&
      other.name == name &&
      other.currentStartAt == currentStartAt &&
      other.isArchived == isArchived &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, name, currentStartAt, isArchived, updatedAt);
}

/// A finished abstinence streak saved permanently on relapse
/// (`muhasaba.habit_streaks`).
class HabitStreak {
  const HabitStreak({
    required this.id,
    required this.habitId,
    required this.startedAt,
    required this.endedAt,
    this.note,
    this.updatedAt,
  });

  final String id;
  final String habitId;
  final DateTime startedAt;
  final DateTime endedAt;
  final String? note;
  final DateTime? updatedAt;

  Duration get duration {
    final diff = endedAt.difference(startedAt);
    return diff.isNegative ? Duration.zero : diff;
  }

  @override
  bool operator ==(Object other) =>
      other is HabitStreak &&
      other.id == id &&
      other.habitId == habitId &&
      other.startedAt == startedAt &&
      other.endedAt == endedAt &&
      other.note == note &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, habitId, startedAt, endedAt, note, updatedAt);
}

/// Computed statistics for a habit at a given moment in time.
class HabitStats {
  const HabitStats({
    required this.currentStreak,
    required this.bestStreak,
    required this.averageStreak,
    required this.relapseCount,
  });

  final Duration currentStreak;
  final Duration bestStreak;
  final Duration averageStreak;
  final int relapseCount;
}

/// Formats a duration into compact readable units such as `4d 6h`, `3h 15m`,
/// or `42m 10s`.
String formatCompactDuration(Duration d) {
  final safe = d.isNegative ? Duration.zero : d;
  final days = safe.inDays;
  final hours = safe.inHours.remainder(24);
  final mins = safe.inMinutes.remainder(60);
  final secs = safe.inSeconds.remainder(60);

  if (days > 0) return hours > 0 ? '${days}d ${hours}h' : '${days}d';
  if (hours > 0) return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
  if (mins > 0) return '${mins}m ${secs}s';
  return '${secs}s';
}

/// Next abstinence milestone and current progress towards it (e.g. `50 days`,
/// `84%`).
class HabitMilestone {
  const HabitMilestone({required this.targetDays, required this.progress});

  static const List<int> _ladderDays = [
    1,
    3,
    7,
    14,
    30,
    50,
    90,
    120,
    180,
    365,
    500,
    730,
    1000,
  ];

  /// Computes the next upcoming day milestone and fractional progress `[0, 1]`
  /// for [elapsed].
  factory HabitMilestone.forDuration(Duration elapsed) {
    final safe = elapsed.isNegative ? Duration.zero : elapsed;
    final elapsedSeconds = safe.inSeconds;
    const secondsPerDay = 86400;

    var target = _ladderDays.last;
    var found = false;
    for (final d in _ladderDays) {
      if (elapsedSeconds < d * secondsPerDay) {
        target = d;
        found = true;
        break;
      }
    }
    if (!found) {
      target = ((safe.inDays ~/ 365) + 1) * 365;
    }

    final ratio = (elapsedSeconds / (target * secondsPerDay)).clamp(0.0, 1.0);
    return HabitMilestone(targetDays: target, progress: ratio);
  }

  final int targetDays;
  final double progress;

  int get percent => (progress * 100).floor().clamp(0, 100);

  String get label => targetDays == 1 ? '1 day' : '$targetDays days';
}
