/// Completion state of a [DayCard].
enum CardStatus {
  pending,
  done,
  skipped;

  static CardStatus fromWire(String value) => switch (value) {
    'done' => CardStatus.done,
    'skipped' => CardStatus.skipped,
    _ => CardStatus.pending,
  };
}

/// Time of day without Flutter's `TimeOfDay` dependency so `domain/` stays
/// pure Dart.
class ClockTime implements Comparable<ClockTime> {
  const ClockTime({required this.hour, required this.minute})
    : assert(hour >= 0 && hour < 24),
      assert(minute >= 0 && minute < 60);

  /// Parses Postgres `time` values like `'07:30:00'` or `'07:30'`.
  static ClockTime? tryParseSql(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return ClockTime(hour: h, minute: m);
  }

  final int hour;
  final int minute;

  int get totalMinutes => hour * 60 + minute;

  /// Duration in minutes from [start] to [end]. If [end] is earlier than
  /// [start], treats the range as crossing midnight into the next day
  /// (e.g. `23:30 → 05:00` = `330` minutes).
  static int durationMinutesBetween(ClockTime start, ClockTime end) {
    final diff = end.totalMinutes - start.totalMinutes;
    return diff >= 0 ? diff : (24 * 60) + diff;
  }

  String toSqlString() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}:00';

  String toDisplayString() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// 12-hour human label such as `7:30 AM` or `1:05 PM`.
  String to12HourString() {
    final period = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$h12:${minute.toString().padLeft(2, '0')} $period';
  }

  @override
  int compareTo(ClockTime other) => totalMinutes.compareTo(other.totalMinutes);

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => toDisplayString();
}

/// A planned or completed card on a specific date.
///
/// Lives in `shared/domain` because `daily_tracker`, `prayer` and `stats` all
/// read cards. Plain value object with no business logic or UI dependencies.
class DayCard {
  const DayCard({
    required this.id,
    required this.tagId,
    required this.cardDate,
    required this.title,
    this.templateId,
    this.startTime,
    this.endTime,
    this.status = CardStatus.pending,
    this.note,
    this.completedAt,
    this.updatedAt,
  });

  final String id;

  /// Most specific tag chosen (top-level tag or sub-tag; see ADR-0004).
  final String tagId;
  final String? templateId;

  /// Calendar date (year/month/day; time portion ignored).
  final DateTime cardDate;
  final String title;
  final ClockTime? startTime;
  final ClockTime? endTime;
  final CardStatus status;
  final String? note;
  final DateTime? completedAt;
  final DateTime? updatedAt;

  /// Whether this card crosses midnight into the next day
  /// (e.g. Sleeping `11:30 PM – 5:00 AM`).
  bool get isOvernight =>
      startTime != null &&
      endTime != null &&
      endTime!.totalMinutes < startTime!.totalMinutes;

  /// Duration in minutes when both [startTime] and [endTime] are set,
  /// including overnight cards that cross midnight.
  int? get durationMinutes {
    if (startTime == null || endTime == null) return null;
    return ClockTime.durationMinutesBetween(startTime!, endTime!);
  }

  DayCard copyWith({
    String? tagId,
    String? Function()? templateId,
    DateTime? cardDate,
    String? title,
    ClockTime? Function()? startTime,
    ClockTime? Function()? endTime,
    CardStatus? status,
    String? Function()? note,
    DateTime? Function()? completedAt,
  }) {
    return DayCard(
      id: id,
      tagId: tagId ?? this.tagId,
      templateId: templateId != null ? templateId() : this.templateId,
      cardDate: cardDate ?? this.cardDate,
      title: title ?? this.title,
      startTime: startTime != null ? startTime() : this.startTime,
      endTime: endTime != null ? endTime() : this.endTime,
      status: status ?? this.status,
      note: note != null ? note() : this.note,
      completedAt: completedAt != null ? completedAt() : this.completedAt,
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DayCard &&
      other.id == id &&
      other.tagId == tagId &&
      other.templateId == templateId &&
      other.cardDate == cardDate &&
      other.title == title &&
      other.startTime == startTime &&
      other.endTime == endTime &&
      other.status == status &&
      other.note == note &&
      other.completedAt == completedAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    tagId,
    templateId,
    cardDate,
    title,
    startTime,
    endTime,
    status,
    note,
    completedAt,
    updatedAt,
  );
}
