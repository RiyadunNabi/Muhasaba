import 'package:material_ui/material_ui.dart';

/// Parses a `#RRGGBB` hex string into a [Color], or returns `null` if invalid.
Color? parseHexColor(String? hex) {
  if (hex == null) return null;
  final cleaned = hex.trim();
  if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(cleaned)) return null;
  final value = int.parse(cleaned.substring(1), radix: 16);
  return Color(0xFF000000 | value);
}

extension HexColorX on Color {
  /// Formats this color as `#RRGGBB` (uppercase).
  String toHexRgb() {
    String channel(double v) =>
        (v * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#${channel(r)}${channel(g)}${channel(b)}'.toUpperCase();
  }
}
