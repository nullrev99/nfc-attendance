import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nfc_attendance/core/theme/app_colors.dart';

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final double la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  const Map<String, Color> text = <String, Color>{
    'textPrimary': AppColors.textPrimary,
    'textSecondary': AppColors.textSecondary,
    'primary': AppColors.primary,
    'secondary': AppColors.secondary,
    'success': AppColors.success,
    'warning': AppColors.warning,
    'error': AppColors.error,
  };

  for (final MapEntry<String, Color> e in text.entries) {
    test('${e.key} reads at ≥ 4.5:1 on white, page and soft surfaces', () {
      for (final Color bg in <Color>[
        AppColors.surface,
        AppColors.background,
        AppColors.surfaceElevated,
      ]) {
        expect(contrast(e.value, bg), greaterThanOrEqualTo(4.5), reason: e.key);
      }
    });
  }

  test('white text on filled buttons is ≥ 4.5:1', () {
    for (final Color c in <Color>[
      AppColors.primary,
      AppColors.warning,
      AppColors.error,
      AppColors.success,
      AppColors.textPrimary,
    ]) {
      expect(contrast(Colors.white, c), greaterThanOrEqualTo(4.5));
    }
  });

  test('primary text on its container is ≥ 4.5:1', () {
    expect(
      contrast(AppColors.primary, AppColors.primaryContainer),
      greaterThanOrEqualTo(4.5),
    );
  });
}
