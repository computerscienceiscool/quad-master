import 'dart:math' as math;
import 'package:flutter/material.dart';

class ColorUtils {
  /// Calculate relative luminance of a color
  /// Based on WCAG 2.0 formula
  static double getLuminance(Color color) {
    final r = _linearize(color.r);
    final g = _linearize(color.g);
    final b = _linearize(color.b);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  static double _linearize(double value) {
    return value <= 0.03928
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  /// WCAG contrast ratio between two relative luminances (1 to 21)
  static double _contrastRatio(double luminanceA, double luminanceB) {
    final lighter = math.max(luminanceA, luminanceB);
    final darker = math.min(luminanceA, luminanceB);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Get contrasting text color (black or white) for a background:
  /// whichever has the higher WCAG contrast ratio against it
  static Color getContrastingTextColor(Color background) {
    return isLight(background) ? Colors.black : Colors.white;
  }

  /// Convert a color to a 32-bit ARGB integer for storage.
  /// Built from the component accessors so it works across Flutter versions
  /// (Color.value is deprecated and Color.toARGB32 needs a newer SDK).
  static int toArgb32(Color color) {
    int channel(double component) => (component * 255.0).round() & 0xff;
    return channel(color.a) << 24 |
        channel(color.r) << 16 |
        channel(color.g) << 8 |
        channel(color.b);
  }

  /// Check if a color is considered "light": black text on it has a higher
  /// contrast ratio than white text
  static bool isLight(Color color) {
    final luminance = getLuminance(color);
    return _contrastRatio(luminance, 0) > _contrastRatio(luminance, 1);
  }

  /// Preset color palette for quadrants
  static final List<Color> quadrantColors = [
    const Color(0xFFFFEB3B), // Yellow
    const Color(0xFFF44336), // Red
    const Color(0xFF4CAF50), // Green
    const Color(0xFF2196F3), // Blue
    const Color(0xFF9C27B0), // Purple
    const Color(0xFFFF9800), // Orange
    const Color(0xFF00BCD4), // Cyan
    const Color(0xFFE91E63), // Pink
    const Color(0xFF607D8B), // Blue Grey
    const Color(0xFF795548), // Brown
    const Color(0xFF009688), // Teal
    const Color(0xFF3F51B5), // Indigo
  ];

  /// Default colors for the four quadrants
  static final List<Color> defaultQuadrantColors = [
    const Color(0xFFFFEB3B), // Top-left: Yellow
    const Color(0xFFF44336), // Top-right: Red
    const Color(0xFF4CAF50), // Bottom-left: Green
    const Color(0xFF2196F3), // Bottom-right: Blue
  ];
}
