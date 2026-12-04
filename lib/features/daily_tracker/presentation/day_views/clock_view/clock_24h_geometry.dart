import 'dart:math' as math;

import 'package:life_tracker/shared/domain/day_card.dart';

/// Pure mathematical model for the continuous 24-hour braided double-ring clock:
///
/// - **Outer ring**: Daytime (`7:00 AM – 5:00 PM`, smoothly entered from
///   `5:00 AM – 7:00 AM` through `6:00 AM` at the bottom).
/// - **Inner ring**: Nighttime (`7:00 PM – 5:00 AM`, smoothly entered from
///   `5:00 PM – 7:00 PM` through `6:00 PM` at the bottom, crossing cleanly over
///   the morning strand).
/// - All 12 clock hour positions (`12, 1, 2, …, 11`) follow standard clockwise
///   analog clock angles (`12` at top = `-π/2`) and are denoted by radial
///   spokes from the center so the rings fill almost the entire dial width.
class Clock24hGeometry {
  const Clock24hGeometry({
    required this.outerRadius,
    required this.innerRadius,
    required this.bandWidth,
  });

  /// Creates large edge-to-edge ring proportions for a square dial of
  /// [clockRadius] (`size / 2`). With hour spokes drawn from the center and
  /// compact hour numbers tucked inside the inner circle, nearly 96% of the
  /// canvas radius is dedicated to the clock itself.
  factory Clock24hGeometry.forRadius(double clockRadius) {
    return Clock24hGeometry(
      outerRadius: clockRadius * 0.85,
      innerRadius: clockRadius * 0.57,
      bandWidth: clockRadius * 0.20,
    );
  }

  final double outerRadius;
  final double innerRadius;
  final double bandWidth;

  /// Outer rim radius of the outer ring.
  double get outerEdgeRadius => outerRadius + bandWidth / 2.0;

  /// Inner rim radius of the inner ring (border of the central spoke wheel).
  double get innerHoleRadius => innerRadius - bandWidth / 2.0;

  /// Normalizes any hour value into `[0, 24)`.
  static double normalizeHour(double hour) {
    final m = hour % 24.0;
    return m < 0 ? m + 24.0 : m;
  }

  /// Converts a [ClockTime] into fractional hours `[0, 24)`.
  static double hoursOf(ClockTime t) => t.hour + t.minute / 60.0;

  /// Standard 12-hour analog clock angle in radians (`12` at top `-π/2`,
  /// increasing clockwise).
  static double angleForHour(double hour) {
    final h12 = normalizeHour(hour) % 12.0;
    return -math.pi / 2.0 + (h12 / 12.0) * 2.0 * math.pi;
  }

  /// Smooth cosine ease in `[0, 1]` with zero slope at both endpoints.
  static double _ease(double u) {
    final c = u.clamp(0.0, 1.0);
    return 0.5 - 0.5 * math.cos(math.pi * c);
  }

  /// Continuous radius of the 24-hour loop at [hour] (`[0, 24)`):
  /// - `5..7 AM`: smooth transition from [innerRadius] → [outerRadius]
  /// - `7 AM..5 PM`: constant [outerRadius] (Day)
  /// - `5..7 PM`: smooth transition from [outerRadius] → [innerRadius]
  /// - `7 PM..5 AM`: constant [innerRadius] (Night)
  double radiusForHour(double hour) {
    final h = normalizeHour(hour);
    if (h >= 5.0 && h < 7.0) {
      final t = _ease((h - 5.0) / 2.0);
      return innerRadius + (outerRadius - innerRadius) * t;
    }
    if (h >= 7.0 && h < 17.0) {
      return outerRadius;
    }
    if (h >= 17.0 && h < 19.0) {
      final t = _ease((h - 17.0) / 2.0);
      return outerRadius + (innerRadius - outerRadius) * t;
    }
    return innerRadius;
  }

  /// Whether [hour] lies on the evening over-pass strand (`5:12 PM – 6:48 PM`)
  /// that visually crosses over the morning strand at 6 o'clock.
  static bool isOverpassHour(double hour) {
    final h = normalizeHour(hour);
    return h >= 17.2 && h <= 18.8;
  }

  /// Maps a tap at polar coordinates ([distanceFromCenter], [angleRadians] in
  /// `atan2(dy, dx)`) to the nearest time-of-day hour in `[0, 24)`, or `null`
  /// if the tap did not land on either ring.
  double? hitTestHour({
    required double distanceFromCenter,
    required double angleRadians,
  }) {
    // Convert atan2 angle (0 at 3 o'clock) into 12-hour clock value [0, 12).
    var fromTop = angleRadians + math.pi / 2.0;
    while (fromTop < 0) {
      fromTop += 2.0 * math.pi;
    }
    fromTop = fromTop % (2.0 * math.pi);
    final hour12 = (fromTop / (2.0 * math.pi)) * 12.0;

    final amHour = hour12; // [0, 12)
    final pmHour = hour12 + 12.0; // [12, 24)
    final amDist = (distanceFromCenter - radiusForHour(amHour)).abs();
    final pmDist = (distanceFromCenter - radiusForHour(pmHour)).abs();
    final maxHitDist = bandWidth * 0.72;

    if (amDist > maxHitDist && pmDist > maxHitDist) return null;

    // Right at the 6 o'clock crossover, prefer the visually top evening strand.
    if ((amDist - pmDist).abs() < 4.0 && isOverpassHour(pmHour)) {
      return pmHour;
    }
    return amDist < pmDist ? amHour : pmHour;
  }
}

/// A single continuous arc segment `[startHour, endHour]` within `[0, 24]` for
/// painting a [DayCard] on the 24-hour clock.
class ClockArcSpan {
  const ClockArcSpan({
    required this.card,
    required this.startHour,
    required this.endHour,
  });

  final DayCard card;
  final double startHour;
  final double endHour;

  bool containsHour(double hour) {
    final h = Clock24hGeometry.normalizeHour(hour);
    return h >= startHour && h <= endHour;
  }
}

/// Converts a [DayCard] with at least a [DayCard.startTime] into 1 or 2
/// non-wrapping `[startHour, endHour]` spans inside `[0, 24]`.
///
/// Overnight cards (e.g. `23:30 → 05:00`) become `[23.5, 24.0]` and `[0.0, 5.0]`
/// so they draw seamlessly across 12 AM on the inner night ring in one single
/// solid color. Cards with only `startTime` render as a visible 20-minute slice.
List<ClockArcSpan> clockSpansForCard(DayCard card) {
  final start = card.startTime;
  if (start == null) return const [];

  final startH = Clock24hGeometry.hoursOf(start);
  final end = card.endTime;
  if (end == null) {
    final fallbackEnd = (startH + 1.0 / 3.0).clamp(startH, 24.0);
    return [ClockArcSpan(card: card, startHour: startH, endHour: fallbackEnd)];
  }

  final endH = Clock24hGeometry.hoursOf(end);
  if (endH == startH) {
    // Zero-minute instant card: draw a crisp visible 12-minute marker slice.
    final tinyEnd = (startH + 0.2).clamp(startH, 24.0);
    return [ClockArcSpan(card: card, startHour: startH, endHour: tinyEnd)];
  }
  if (endH > startH) {
    return [ClockArcSpan(card: card, startHour: startH, endHour: endH)];
  }
  // Overnight card crossing midnight (`endH < startH`).
  return [
    ClockArcSpan(card: card, startHour: startH, endHour: 24.0),
    if (endH > 0) ClockArcSpan(card: card, startHour: 0.0, endHour: endH),
  ];
}

/// Returns the continuous unwrapped `[startHour, endHour]` interval (where
/// overnight cards have `endHour > 24.0`, e.g. `[23.5, 29.0]`) used to center
/// a card's title cleanly once across its entire arc.
({double startHour, double endHour})? continuousRangeForCard(DayCard card) {
  final start = card.startTime;
  if (start == null) return null;
  final startH = Clock24hGeometry.hoursOf(start);
  final end = card.endTime;
  if (end == null) {
    return (startHour: startH, endHour: startH + 1.0 / 3.0);
  }
  final endH = Clock24hGeometry.hoursOf(end);
  if (endH == startH) {
    return (startHour: startH, endHour: startH + 0.2);
  }
  if (endH > startH) {
    return (startHour: startH, endHour: endH);
  }
  return (startHour: startH, endHour: endH + 24.0);
}

/// Splits a continuous `[startHour, endHour]` span into pieces classified by
/// whether they belong to the evening over-pass (`[17.2, 18.8]`) so the painter
/// can render the 6 o'clock braid with true over/under depth while keeping each
/// card one seamless single color.
List<({double start, double end, bool overpass})> splitForOverpass(
  double startHour,
  double endHour,
) {
  const overStart = 17.2;
  const overEnd = 18.8;
  if (endHour <= startHour) return const [];

  final pieces = <({double start, double end, bool overpass})>[];
  var cursor = startHour;

  if (cursor < overStart) {
    final segEnd = math.min(endHour, overStart);
    pieces.add((start: cursor, end: segEnd, overpass: false));
    cursor = segEnd;
  }
  if (cursor < overEnd && endHour > overStart) {
    final segStart = math.max(cursor, overStart);
    final segEnd = math.min(endHour, overEnd);
    if (segEnd > segStart) {
      pieces.add((start: segStart, end: segEnd, overpass: true));
      cursor = segEnd;
    }
  }
  if (cursor < endHour) {
    pieces.add((start: cursor, end: endHour, overpass: false));
  }
  return pieces;
}
