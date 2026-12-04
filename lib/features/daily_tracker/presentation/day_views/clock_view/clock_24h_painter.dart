import 'dart:math' as math;

import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_geometry.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:material_ui/material_ui.dart';

/// Render specification for one card's color and spans on the 24-hour clock.
class ClockCardSlice {
  const ClockCardSlice({
    required this.card,
    required this.color,
    required this.spans,
  });

  final DayCard card;
  final Color color;
  final List<ClockArcSpan> spans;
}

/// Paints the braided double-ring 24-hour clock:
/// - Neutral empty-track double loop with smooth 6 o'clock crossover
/// - Every scheduled card in ONE continuous solid color along its exact arc
/// - Crisp thin separators at card boundaries
/// - Selected card highlight halo
/// - Live current-time marker dot (when viewing Today)
/// - All 12 clock hour numbers (`12, 1, 2, …, 11`) and tick marks around dial
class Clock24hPainter extends CustomPainter {
  const Clock24hPainter({
    required this.slices,
    required this.canvasColor,
    required this.trackColor,
    required this.trackBorderColor,
    required this.majorLabelColor,
    required this.minorLabelColor,
    required this.tickColor,
    required this.nowIndicatorColor,
    this.selectedCardId,
    this.currentHour,
  });

  final List<ClockCardSlice> slices;
  final Color canvasColor;
  final Color trackColor;
  final Color trackBorderColor;
  final Color majorLabelColor;
  final Color minorLabelColor;
  final Color tickColor;
  final Color nowIndicatorColor;
  final String? selectedCardId;
  final double? currentHour;

  Offset _pointAt(Offset center, Clock24hGeometry geo, double hour) {
    final r = geo.radiusForHour(hour);
    final theta = Clock24hGeometry.angleForHour(hour);
    return Offset(
      center.dx + r * math.cos(theta),
      center.dy + r * math.sin(theta),
    );
  }

  /// Builds a smooth polyline path along `(r(h), θ(h))` from [startHour] to
  /// [endHour].
  Path _buildCurvePath(
    Offset center,
    Clock24hGeometry geo,
    double startHour,
    double endHour,
  ) {
    final path = Path();
    final span = endHour - startHour;
    if (span <= 0) return path;

    // ~12 samples per hour produces mathematically smooth curves on any DPI.
    final steps = math.max(2, (span * 14).ceil());
    for (var i = 0; i <= steps; i++) {
      final h = startHour + (span * i / steps);
      final pt = _pointAt(center, geo, h);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    return path;
  }

  void _strokeSpan(
    Canvas canvas,
    Offset center,
    Clock24hGeometry geo,
    double startHour,
    double endHour,
    Paint paint,
  ) {
    if (endHour <= startHour) return;
    canvas.drawPath(_buildCurvePath(center, geo, startHour, endHour), paint);
  }

  void _drawBoundaryCut(
    Canvas canvas,
    Offset center,
    Clock24hGeometry geo,
    double hour,
    Paint cutPaint,
  ) {
    final r = geo.radiusForHour(hour);
    final theta = Clock24hGeometry.angleForHour(hour);
    final half = geo.bandWidth / 2.0 + 0.6;
    final p1 = Offset(
      center.dx + (r - half) * math.cos(theta),
      center.dy + (r - half) * math.sin(theta),
    );
    final p2 = Offset(
      center.dx + (r + half) * math.cos(theta),
      center.dy + (r + half) * math.sin(theta),
    );
    canvas.drawLine(p1, p2, cutPaint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final clockRadius = math.min(size.width, size.height) / 2.0;
    final geo = Clock24hGeometry.forRadius(clockRadius);

    final baseTrackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = geo.bandWidth
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.round
      ..color = trackColor;

    final trackEdgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = geo.bandWidth + 1.6
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.round
      ..color = trackBorderColor;

    final bridgeHaloPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = geo.bandWidth + 5.5
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.round
      ..color = canvasColor;

    final cutPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = canvasColor;

    // -------------------------------------------------------------------------
    // Pass 1: Under-layer neutral track (0..17.25 and 18.75..24, including the
    // morning 5..7 AM under-pass).
    // -------------------------------------------------------------------------
    _strokeSpan(canvas, center, geo, 0.0, 17.25, trackEdgePaint);
    _strokeSpan(canvas, center, geo, 18.75, 24.0, trackEdgePaint);
    _strokeSpan(canvas, center, geo, 0.0, 17.25, baseTrackPaint);
    _strokeSpan(canvas, center, geo, 18.75, 24.0, baseTrackPaint);

    // -------------------------------------------------------------------------
    // Pass 2: Under-layer card ribbons (all segments outside [17.2, 18.8]).
    // -------------------------------------------------------------------------
    for (final slice in slices) {
      final isSkipped = slice.card.status == CardStatus.skipped;
      final isSelected = slice.card.id == selectedCardId;
      final cardPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? geo.bandWidth + 3.0 : geo.bandWidth
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.round
        ..color = isSkipped ? slice.color.withValues(alpha: 0.42) : slice.color;

      for (final span in slice.spans) {
        for (final piece in splitForOverpass(span.startHour, span.endHour)) {
          if (!piece.overpass) {
            // Tiny overlap into the overpass seam prevents subpixel hairline gaps.
            final segEnd = piece.end == 17.2
                ? math.min(span.endHour, 17.26)
                : piece.end;
            final segStart = piece.start == 18.8
                ? math.max(span.startHour, 18.74)
                : piece.start;
            _strokeSpan(canvas, center, geo, segStart, segEnd, cardPaint);
          }
        }
      }
    }

    // Draw subtle boundary cuts for under-layer card starts/ends.
    for (final slice in slices) {
      for (final span in slice.spans) {
        if (!Clock24hGeometry.isOverpassHour(span.startHour) &&
            span.startHour > 0.0) {
          _drawBoundaryCut(canvas, center, geo, span.startHour, cutPaint);
        }
        if (!Clock24hGeometry.isOverpassHour(span.endHour) &&
            span.endHour < 24.0) {
          _drawBoundaryCut(canvas, center, geo, span.endHour, cutPaint);
        }
      }
    }

    // -------------------------------------------------------------------------
    // Pass 3: 6 o'clock evening over-pass bridge halo + track + over-layer
    // card ribbons (5:12 PM .. 6:48 PM crosses cleanly OVER 5..7 AM!).
    // -------------------------------------------------------------------------
    _strokeSpan(canvas, center, geo, 17.32, 18.68, bridgeHaloPaint);
    _strokeSpan(canvas, center, geo, 17.2, 18.8, trackEdgePaint);
    _strokeSpan(canvas, center, geo, 17.2, 18.8, baseTrackPaint);

    for (final slice in slices) {
      final isSkipped = slice.card.status == CardStatus.skipped;
      final isSelected = slice.card.id == selectedCardId;
      final cardPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? geo.bandWidth + 3.0 : geo.bandWidth
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.round
        ..color = isSkipped ? slice.color.withValues(alpha: 0.42) : slice.color;

      for (final span in slice.spans) {
        for (final piece in splitForOverpass(span.startHour, span.endHour)) {
          if (piece.overpass) {
            _strokeSpan(canvas, center, geo, piece.start, piece.end, cardPaint);
          }
        }
      }
    }

    for (final slice in slices) {
      for (final span in slice.spans) {
        if (Clock24hGeometry.isOverpassHour(span.startHour)) {
          _drawBoundaryCut(canvas, center, geo, span.startHour, cutPaint);
        }
        if (Clock24hGeometry.isOverpassHour(span.endHour)) {
          _drawBoundaryCut(canvas, center, geo, span.endHour, cutPaint);
        }
      }
    }

    // -------------------------------------------------------------------------
    // Pass 4: Live current-time indicator dot on the ring (when viewing Today).
    // -------------------------------------------------------------------------
    if (currentHour != null) {
      final pt = _pointAt(center, geo, currentHour!);
      canvas.drawCircle(pt, geo.bandWidth * 0.42, Paint()..color = canvasColor);
      canvas.drawCircle(
        pt,
        geo.bandWidth * 0.28,
        Paint()..color = nowIndicatorColor,
      );
    }

    // -------------------------------------------------------------------------
    // Pass 5: All 12 clock hour ticks and numbers (12, 1, 2, …, 11).
    // -------------------------------------------------------------------------
    final tickInnerMajor = clockRadius * 0.818;
    final tickOuterMajor = clockRadius * 0.862;
    final tickInnerMinor = clockRadius * 0.824;
    final tickOuterMinor = clockRadius * 0.854;
    final labelRadius = clockRadius * 0.935;

    for (var h = 1; h <= 12; h++) {
      final isMajor = h % 3 == 0;
      final theta = Clock24hGeometry.angleForHour(h.toDouble());
      final cosT = math.cos(theta);
      final sinT = math.sin(theta);

      final tPaint = Paint()
        ..color = isMajor ? majorLabelColor : tickColor
        ..strokeWidth = isMajor ? 2.0 : 1.3
        ..strokeCap = StrokeCap.round;

      final rIn = isMajor ? tickInnerMajor : tickInnerMinor;
      final rOut = isMajor ? tickOuterMajor : tickOuterMinor;
      canvas.drawLine(
        Offset(center.dx + rIn * cosT, center.dy + rIn * sinT),
        Offset(center.dx + rOut * cosT, center.dy + rOut * sinT),
        tPaint,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: '$h',
          style: TextStyle(
            fontSize: isMajor ? 14 : 11.5,
            fontWeight: isMajor ? FontWeight.w700 : FontWeight.w600,
            color: isMajor ? majorLabelColor : minorLabelColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final labelCenter = Offset(
        center.dx + labelRadius * cosT,
        center.dy + labelRadius * sinT,
      );
      tp.paint(
        canvas,
        Offset(
          labelCenter.dx - tp.width / 2.0,
          labelCenter.dy - tp.height / 2.0,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(Clock24hPainter oldDelegate) {
    return oldDelegate.slices != slices ||
        oldDelegate.canvasColor != canvasColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.selectedCardId != selectedCardId ||
        oldDelegate.currentHour != currentHour;
  }
}
