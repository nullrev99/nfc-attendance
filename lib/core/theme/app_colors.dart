import 'package:material_ui/material_ui.dart';

/// Light, white palette. Every text and status color is at least 4.5:1
/// against white (WCAG AA), checked in `test/core/app_colors_test.dart`.
abstract final class AppColors {
  static const Color background = Color(0xFFF2F6F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceElevated = Color(0xFFEDF3F1);
  static const Color border = Color(0xFFDCE6E2);

  static const Color primary = Color(0xFF047857); // Emerald 700
  static const Color primaryDark = Color(0xFF065F46); // Emerald 800
  static const Color primaryContainer = Color(0xFFD1FAE5);
  static const Color secondary = Color(0xFF0E7490); // Cyan 700
  static const Color secondaryDark = Color(0xFF155E75); // Cyan 800

  static const Color success = Color(0xFF147A36);
  static const Color warning = Color(0xFFA14A08);
  static const Color error = Color(0xFFC81E1E);

  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF526077);

  /// Soft gradient used on hero panels and primary call-to-action surfaces.
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: <Color>[primary, primaryDark, secondaryDark],
  );

  /// Softer brand tint for small icon badges.
  static const LinearGradient mintGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: <Color>[Color(0xFFE7F9F1), Color(0xFFD5F0F7)],
  );
}
