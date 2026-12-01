import 'package:flutter/material.dart';

/// Yeşil-beyaz (Bursaspor) renk şeması. Bayrak kırmızısı sadece vurgu içindir.
class Brand {
  static const green = Color(0xFF0A8F45);
  static const greenDark = Color(0xFF066A33);
  static const greenDeep = Color(0xFF04481F);
  static const greenTint = Color(0xFFE6F4EB);
  static const flagRed = Color(0xFFE30A17);

  static ThemeData theme() {
    final cs = ColorScheme.fromSeed(seedColor: green, brightness: Brightness.light).copyWith(
      primary: green,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFCDEBD8),
      onPrimaryContainer: greenDeep,
      secondary: greenDark,
      surface: Colors.white,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF4FAF6),
      surfaceContainer: greenTint,
      surfaceContainerHighest: const Color(0xFFDCEEE2),
      error: flagRed,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      scaffoldBackgroundColor: const Color(0xFFF7FBF8),
      visualDensity: VisualDensity.compact,
      cardTheme: CardThemeData(color: Colors.white, elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Color(0xFFD5E8DB)))),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white)),
      inputDecorationTheme: const InputDecorationTheme(focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: green, width: 2))),
      tabBarTheme: const TabBarThemeData(labelColor: greenDark, indicatorColor: green, unselectedLabelColor: Colors.black54),
      dividerTheme: const DividerThemeData(color: Color(0xFFD5E8DB)),
    );
  }
}
