import 'dart:math' as math;

import 'package:life_tracker/features/daily_tracker/presentation/day_views/clock_view/clock_24h_geometry.dart';
import 'package:life_tracker/shared/domain/day_card.dart';
import 'package:material_ui/material_ui.dart';

/// Placement mode selected for painting a card's title onto its clock ribbon.
enum ClockTitleMode { curvedNormal, curvedCompact, radial }

/// Chooses the clearest way to fit a card's title onto its ribbon based on
/// the available tangential arc length versus radial band thickness.
///
/// Long blocks use curved tangential text; narrow blocks like 15–30 minute
/// prayer cards rotate radially across the band thickness so titles stay
/// visible and crisp instead of being hidden.
ClockTitleMode chooseClockTitleMode({
  required double normalTitleWidth,
  required double compactTitleWidth,
  required double totalArcPx,
  required double bandWidth,
}) {
  final tangentialBudget = totalArcPx - 8.0;
  final radialBudget = bandWidth - 4.0;

  if (tangentialBudget >= 20.0 && normalTitleWidth <= tangentialBudget) {
    return ClockTitleMode.curvedNormal;
  }
  if (tangentialBudget >= 20.0 && compactTitleWidth <= tangentialBudget) {
    return ClockTitleMode.curvedCompact;
  }
  if (radialBudget > tangentialBudget || totalArcPx < 36.0) {
    return ClockTitleMode.radial;
  }
  return ClockTitleMode.curvedNormal;
}

/// Render specification for one card's solid color and spans on the 24h clock.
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

/// Paints the edge-to-edge braided double-ring 24-hour visual clock:
/// - 12 radial hour spokes radiating from the center all the way to the outer
///   rim (with compact hour labels `12, 1, …, 11` tucked inside the inner ring
///   so zero space is wasted outside the dial)
/// - Neutral empty-track double loop with smooth 6 o'clock over/under crossover
/// - Every scheduled card in ONE continuous solid color along its exact arc
/// - Curved upright card titles painted directly on top of each card's ribbon
/// - Selected card highlight and live current-time indicator dot
class Clock24hPainter extends CustomPainter {
  const Clock24hPainter({
    required this.slices,
    required this.canvasColor,
    required this.trackColor,
    required this.trackBorderColor,
    required this.majorSpokeColor,
    required this.minorSpokeColor,
    required this.majorLabelColor,
    required this.minorLabelColor,
    required this.nowIndicatorColor,
    this.selectedCardId,
    this.currentHour,
  });

  final List<ClockCardSlice> slices;
  final Color canvasColor;
  final Color trackColor;
  final Color trackBorderColor;
  final Color majorSpokeColor;
  final Color minorSpokeColor;
  final Color majorLabelColor;
  final Color minorLabelColor;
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

    final steps = math.max(2, (span * 16).ceil());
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
    final half = geo.bandWidth / 2.0 + 0.8;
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

  /// Computes the approximate pixel arc length of the 24h curve between
  /// [startHour] and [endHour].
  double _arcLengthPx(
    Offset center,
    Clock24hGeometry geo,
    double startHour,
    double endHour,
  ) {
    final span = endHour - startHour;
    if (span <= 0) return 0;
    final steps = math.max(4, (span * 8).ceil());
    var total = 0.0;
    var prev = _pointAt(center, geo, startHour);
    for (var i = 1; i <= steps; i++) {
      final next = _pointAt(center, geo, startHour + span * i / steps);
      total += (next - prev).distance;
      prev = next;
    }
    return total;
  }

  /// Paints [slice.card.title] directly onto the card's colored ribbon:
  /// - Wide arcs use curved upright text along the ribbon centerline.
  /// - Short/narrow arcs (such as 15–30 minute prayer cards) shrink or rotate
  ///   radially across the band thickness so titles remain visible and legible.
  void _drawCardTitleOnArc(
    Canvas canvas,
    Offset center,
    Clock24hGeometry geo,
    ClockCardSlice slice, {
    required bool overpassOnly,
  }) {
    final range = continuousRangeForCard(slice.card);
    if (range == null) return;

    final midHour = (range.startHour + range.endHour) / 2.0;
    final midInOverpass = Clock24hGeometry.isOverpassHour(midHour);
    if (midInOverpass != overpassOnly) return;

    final rawTitle = slice.card.title.trim();
    if (rawTitle.isEmpty) return;

    final totalArcPx = _arcLengthPx(
      center,
      geo,
      range.startHour,
      range.endHour,
    );
    if (totalArcPx < 3.0) return;

    final isSkipped = slice.card.status == CardStatus.skipped;
    final isBrightFill = slice.color.computeLuminance() > 0.42;
    final baseTextColor = isBrightFill ? const Color(0xFF0B0F17) : Colors.white;
    final textColor = isSkipped
        ? baseTextColor.withValues(alpha: 0.72)
        : baseTextColor;

    final normalFont = (geo.bandWidth * 0.34).clamp(9.5, 13.0);
    final compactFont = (geo.bandWidth * 0.25).clamp(8.0, 10.0);

    double measureWidth(String text, double fontSize) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      return tp.width;
    }

    final mode = chooseClockTitleMode(
      normalTitleWidth: measureWidth(rawTitle, normalFont),
      compactTitleWidth: measureWidth(rawTitle, compactFont),
      totalArcPx: totalArcPx,
      bandWidth: geo.bandWidth,
    );

    if (mode == ClockTitleMode.radial) {
      _drawRadialCardTitle(
        canvas,
        center,
        geo,
        midHour: midHour,
        rawTitle: rawTitle,
        totalArcPx: totalArcPx,
        textColor: textColor,
      );
      return;
    }

    final fontSize = mode == ClockTitleMode.curvedCompact
        ? compactFont
        : normalFont;
    final maxWidth = totalArcPx - 8.0;
    if (maxWidth < 16.0) return;

    final style = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      color: textColor,
      letterSpacing: 0.1,
    );

    // Trim with ellipsis if the title is wider than the card's colored arc
    // (slicing by Unicode code points so emojis never split surrogate pairs).
    var labelRunes = rawTitle.runes.toList();
    List<TextPainter> layoutRunes(List<int> runes) => [
      for (final rune in runes)
        TextPainter(
          text: TextSpan(text: String.fromCharCode(rune), style: style),
          textDirection: TextDirection.ltr,
        )..layout(),
    ];

    var charPainters = layoutRunes(labelRunes);
    double sumWidth(List<TextPainter> list) =>
        list.fold<double>(0.0, (s, p) => s + p.width);

    const ellipsisRune = 0x2026; // '…'
    while (sumWidth(charPainters) > maxWidth && labelRunes.length > 2) {
      labelRunes = [
        ...labelRunes.sublist(0, labelRunes.length - 2),
        ellipsisRune,
      ];
      charPainters = layoutRunes(labelRunes);
    }
    final labelWidth = sumWidth(charPainters);
    if (labelWidth > maxWidth) return;

    // Determine whether the midpoint sits on the top or bottom half of the
    // clock so text always reads left-to-right right-side-up.
    final midTheta = Clock24hGeometry.angleForHour(midHour);
    final bottomHalf = math.sin(midTheta) > 0.18;

    // Convert pixel offsets along the curve into hour offsets using local speed.
    final midR = geo.radiusForHour(midHour);
    final pxPerHour = (2.0 * math.pi * midR) / 12.0;
    if (pxPerHour <= 0) return;

    final startOffsetPx = -labelWidth / 2.0;
    var cursorPx = startOffsetPx;
    const eps = 0.02;

    for (final tp in charPainters) {
      final charCenterPx = cursorPx + tp.width / 2.0;
      // Top half advances clockwise (+h); bottom half advances counter-clockwise
      // (-h) so characters read upright from left to right.
      final hourAtChar = bottomHalf
          ? midHour - (charCenterPx / pxPerHour)
          : midHour + (charCenterPx / pxPerHour);

      final pt = _pointAt(center, geo, hourAtChar);
      final pBefore = _pointAt(center, geo, hourAtChar - eps);
      final pAfter = _pointAt(center, geo, hourAtChar + eps);
      var tangent = math.atan2(pAfter.dy - pBefore.dy, pAfter.dx - pBefore.dx);
      if (bottomHalf) {
        tangent += math.pi;
      }

      canvas.save();
      canvas.translate(pt.dx, pt.dy);
      canvas.rotate(tangent);
      tp.paint(canvas, Offset(-tp.width / 2.0, -tp.height / 2.0));
      canvas.restore();

      cursorPx += tp.width;
    }
  }

  /// Paints a compact radially-rotated title across the ring band thickness
  /// for narrow cards (e.g. 15–30 minute prayers like Fajr, Dhuhr, Asr,
  /// Maghrib, Isha), automatically stepping font size down before truncating.
  void _drawRadialCardTitle(
    Canvas canvas,
    Offset center,
    Clock24hGeometry geo, {
    required double midHour,
    required String rawTitle,
    required double totalArcPx,
    required Color textColor,
  }) {
    final radialBudget = geo.bandWidth - 3.5;
    if (radialBudget < 12.0) return;

    // Keep text height comfortable inside narrow slices while never dropping
    // below readable micro-label size.
    final maxByArcHeight = math.max(6.8, totalArcPx * 0.72);
    var fontSize = math
        .min((geo.bandWidth * 0.27).clamp(7.5, 10.5), maxByArcHeight)
        .clamp(6.8, 10.5);

    TextPainter buildPainter(String text, double size) {
      return TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w700,
            color: textColor,
            letterSpacing: 0.0,
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    }

    var tp = buildPainter(rawTitle, fontSize);
    // Shrink font smoothly down to 6.8px so full prayer names like "Maghrib"
    // fit across the ring width without truncation whenever possible.
    while (tp.width > radialBudget && fontSize > 6.8) {
      fontSize = math.max(6.8, fontSize - 0.5);
      tp = buildPainter(rawTitle, fontSize);
    }

    // Truncate by Unicode runes with ellipsis only if still wider than band.
    if (tp.width > radialBudget) {
      var runes = rawTitle.runes.toList();
      const ellipsisRune = 0x2026;
      while (tp.width > radialBudget && runes.length > 2) {
        runes = [...runes.sublist(0, runes.length - 2), ellipsisRune];
        tp = buildPainter(String.fromCharCodes(runes), fontSize);
      }
    }

    final pt = _pointAt(center, geo, midHour);
    final theta = Clock24hGeometry.angleForHour(midHour);
    // Keep radial text upright left-to-right on both left and right halves.
    final rotation = math.cos(theta) >= 0 ? theta : theta + math.pi;

    canvas.save();
    canvas.translate(pt.dx, pt.dy);
    canvas.rotate(rotation);
    tp.paint(canvas, Offset(-tp.width / 2.0, -tp.height / 2.0));
    canvas.restore();
  }

  /// Draws the 12 center-to-rim hour spokes (just like a segmented clock wheel)
  /// plus compact hour numerals tucked inside the inner ring.
  void _drawHourSpokesAndInnerNumbers(
    Canvas canvas,
    Offset center,
    Clock24hGeometry geo,
  ) {
    final outerRim = geo.outerEdgeRadius;
    final labelRadius = (geo.innerHoleRadius - 14.0).clamp(
      geo.innerHoleRadius * 0.62,
      geo.innerHoleRadius - 10.0,
    );

    // Subtle concentric border around the inner wheel and outer rim.
    final wheelRimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = minorSpokeColor;
    canvas.drawCircle(center, geo.innerHoleRadius, wheelRimPaint);

    // 12 radial spokes radiating straight from center to the inner ring edge
    // (the full-span hairline continuation across bands is drawn after cards
    // so hour divisions stay subtly visible across every block too!).
    for (var h = 1; h <= 12; h++) {
      final isMajor = h % 3 == 0;
      final theta = Clock24hGeometry.angleForHour(h.toDouble());
      final cosT = math.cos(theta);
      final sinT = math.sin(theta);

      final spokePaint = Paint()
        ..color = isMajor ? majorSpokeColor : minorSpokeColor
        ..strokeWidth = isMajor ? 1.5 : 0.9
        ..strokeCap = StrokeCap.round;

      // Spoke from center all the way to the outer rim underneath the rings.
      canvas.drawLine(
        center,
        Offset(center.dx + outerRim * cosT, center.dy + outerRim * sinT),
        spokePaint,
      );

      // Compact hour numeral sitting cleanly beside its spoke just inside the
      // inner ring with a small canvas halo so the spoke never strikes through
      // the digits.
      final tp = TextPainter(
        text: TextSpan(
          text: '$h',
          style: TextStyle(
            fontSize: isMajor ? 12.0 : 10.0,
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

      // Clean circular backdrop so the number sits crisply over its spoke.
      canvas.drawCircle(
        labelCenter,
        math.max(tp.width, tp.height) * 0.62,
        Paint()..color = canvasColor,
      );

      tp.paint(
        canvas,
        Offset(
          labelCenter.dx - tp.width / 2.0,
          labelCenter.dy - tp.height / 2.0,
        ),
      );
    }

    // Crisp central hub dot where all 12 hour spokes meet.
    canvas.drawCircle(center, 3.8, Paint()..color = majorSpokeColor);
  }

  /// Draws subtle translucent hour division hairlines across the rings so every
  /// hour boundary remains readable even across long multi-hour colored cards.
  void _drawBandHourMarks(
    Canvas canvas,
    Offset center,
    Clock24hGeometry geo, {
    required bool overpassOnly,
  }) {
    final outerInner = geo.outerRadius - geo.bandWidth / 2.0;
    final outerOuter = geo.outerRadius + geo.bandWidth / 2.0;
    final innerInner = geo.innerRadius - geo.bandWidth / 2.0;
    final innerOuter = geo.innerRadius + geo.bandWidth / 2.0;

    for (var h = 1; h <= 12; h++) {
      final isSix = h == 6;
      if (isSix != overpassOnly) continue;

      final isMajor = h % 3 == 0;
      final theta = Clock24hGeometry.angleForHour(h.toDouble());
      final cosT = math.cos(theta);
      final sinT = math.sin(theta);

      final markPaint = Paint()
        ..color = canvasColor.withValues(alpha: isMajor ? 0.34 : 0.22)
        ..strokeWidth = isMajor ? 1.3 : 0.9;

      if (isSix) {
        final midR = (geo.outerRadius + geo.innerRadius) / 2.0;
        final r1 = midR - geo.bandWidth / 2.0;
        final r2 = midR + geo.bandWidth / 2.0;
        canvas.drawLine(
          Offset(center.dx + r1 * cosT, center.dy + r1 * sinT),
          Offset(center.dx + r2 * cosT, center.dy + r2 * sinT),
          markPaint,
        );
      } else {
        canvas.drawLine(
          Offset(center.dx + innerInner * cosT, center.dy + innerInner * sinT),
          Offset(center.dx + innerOuter * cosT, center.dy + innerOuter * sinT),
          markPaint,
        );
        canvas.drawLine(
          Offset(center.dx + outerInner * cosT, center.dy + outerInner * sinT),
          Offset(center.dx + outerOuter * cosT, center.dy + outerOuter * sinT),
          markPaint,
        );
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final clockRadius = math.min(size.width, size.height) / 2.0;
    final geo = Clock24hGeometry.forRadius(clockRadius);

    // -------------------------------------------------------------------------
    // Pass 0: Center-to-rim 12-hour spoke wheel + compact inner hour numerals.
    // -------------------------------------------------------------------------
    _drawHourSpokesAndInnerNumbers(canvas, center, geo);

    final baseTrackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = geo.bandWidth
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.round
      ..color = trackColor;

    final trackEdgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = geo.bandWidth + 1.8
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.round
      ..color = trackBorderColor;

    final bridgeHaloPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = geo.bandWidth + 6.0
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.round
      ..color = canvasColor;

    final cutPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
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
    // Pass 2: Under-layer card ribbons + subtle hour marks + card titles.
    // -------------------------------------------------------------------------
    for (final slice in slices) {
      final isSkipped = slice.card.status == CardStatus.skipped;
      final isSelected = slice.card.id == selectedCardId;
      final cardPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? geo.bandWidth + 3.5 : geo.bandWidth
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.round
        ..color = isSkipped ? slice.color.withValues(alpha: 0.42) : slice.color;

      for (final span in slice.spans) {
        for (final piece in splitForOverpass(span.startHour, span.endHour)) {
          if (!piece.overpass) {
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

    _drawBandHourMarks(canvas, center, geo, overpassOnly: false);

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

    for (final slice in slices) {
      _drawCardTitleOnArc(canvas, center, geo, slice, overpassOnly: false);
    }

    // -------------------------------------------------------------------------
    // Pass 3: 6 o'clock evening over-pass bridge + ribbons + card titles.
    // -------------------------------------------------------------------------
    _strokeSpan(canvas, center, geo, 17.32, 18.68, bridgeHaloPaint);
    _strokeSpan(canvas, center, geo, 17.2, 18.8, trackEdgePaint);
    _strokeSpan(canvas, center, geo, 17.2, 18.8, baseTrackPaint);

    for (final slice in slices) {
      final isSkipped = slice.card.status == CardStatus.skipped;
      final isSelected = slice.card.id == selectedCardId;
      final cardPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? geo.bandWidth + 3.5 : geo.bandWidth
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

    _drawBandHourMarks(canvas, center, geo, overpassOnly: true);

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

    for (final slice in slices) {
      _drawCardTitleOnArc(canvas, center, geo, slice, overpassOnly: true);
    }

    // -------------------------------------------------------------------------
    // Pass 4: Live current-time indicator dot on the ring (when viewing Today).
    // -------------------------------------------------------------------------
    if (currentHour != null) {
      final pt = _pointAt(center, geo, currentHour!);
      canvas.drawCircle(pt, geo.bandWidth * 0.28, Paint()..color = canvasColor);
      canvas.drawCircle(
        pt,
        geo.bandWidth * 0.19,
        Paint()..color = nowIndicatorColor,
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
