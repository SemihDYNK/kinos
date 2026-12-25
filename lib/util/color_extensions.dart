import 'package:flutter/material.dart';

extension ColorHelper on String {
  Color get toColor {
    int hash = 0;
    for (int i = 0; i < length; i++) {
      hash = codeUnitAt(i) + ((hash << 5) - hash);
    }

    double hue = (hash % 360).abs().toDouble();
    double saturation = 0.2;
    double lightness = 0.5;

    return HSLColor.fromAHSL(1.0, hue, saturation, lightness).toColor();
  }
}

Color? colorFromJson(dynamic color) {
  if (color == null) return null;

  if (color is Map<String, dynamic>) {
    return Color.from(
      alpha: color['alpha'] ?? 1.0,
      red: color['red'] ?? 1.0,
      green: color['green'] ?? 1.0,
      blue: color['blue'] ?? 1.0,
    );
  }

  // Deprecated format (integer value)
  if (color is int) {
    return Color(color);
  }

  return null;
}

extension ColorExtensions on Color {
  Map<String, dynamic> get toMap {
    return {
      'alpha': a,
      'red': r,
      'green': g,
      'blue': b,
    };
  }
}
