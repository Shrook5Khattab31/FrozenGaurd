import 'package:flutter/material.dart';

import '../models/cold_room.dart';

class StatusColors {
  const StatusColors({
    required this.main,
    required this.softBg,
    required this.border,
    required this.darkText,
    required this.icon,
  });

  final Color main;
  final Color softBg;
  final Color border;
  final Color darkText;
  final IconData icon;
}

class FrozenGuardTheme {
  const FrozenGuardTheme._();

  static const Color bg = Color(0xFFF5F7FB);
  static const Color card = Colors.white;
  static const Color ink = Color(0xFF0F172A);
  static const Color subInk = Color(0xFF64748B);
  static const Color line = Color(0xFFE2E8F0);
  static const Color brand = Color(0xFF0284C7);
  static const Color brandSoft = Color(0xFFE0F2FE);

  // Green (80-100%), Amber (50-79%), Red (0-49%)
  static const Color green = Color(0xFF16A34A);
  static const Color amber = Color(0xFFEA580C);
  static const Color red = Color(0xFFDC2626);

  static StatusColors colorsFor(HealthLevel level) {
    switch (level) {
      case HealthLevel.healthy:
        return const StatusColors(
          main: green,
          softBg: Color(0xFFDCFCE7),
          border: Color(0xFF86EFAC),
          darkText: Color(0xFF14532D),
          icon: Icons.check_circle_rounded,
        );
      case HealthLevel.warning:
        return const StatusColors(
          main: amber,
          softBg: Color(0xFFFFEDD5),
          border: Color(0xFFFDBA74),
          darkText: Color(0xFF7C2D12),
          icon: Icons.warning_amber_rounded,
        );
      case HealthLevel.critical:
        return const StatusColors(
          main: red,
          softBg: Color(0xFFFEE2E2),
          border: Color(0xFFFCA5A5),
          darkText: Color(0xFF7F1D1D),
          icon: Icons.error_rounded,
        );
    }
  }

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: brand,
      brightness: Brightness.light,
      surface: card,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      appBarTheme: const AppBarTheme(
        backgroundColor: card,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: line, width: 1.2),
        ),
      ),
    );
  }
}
