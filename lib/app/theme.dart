import 'package:flutter/material.dart';

class TaghraColors {
  static const background = Color(0xFFF8F7F3);
  static const sage = Color(0xFF738B78);
  static const charcoal = Color(0xFF29342D);
  static const card = Colors.white;
  static const border = Color(0xFFE4E2DA);
}

ThemeData buildTaghraTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: TaghraColors.sage,
    primary: TaghraColors.sage,
    onPrimary: Colors.white,
    surface: TaghraColors.background,
    onSurface: TaghraColors.charcoal,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: TaghraColors.background,
    cardTheme: CardThemeData(
      color: TaghraColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: TaghraColors.border),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: TaghraColors.background,
      foregroundColor: TaghraColors.charcoal,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: TaghraColors.sage.withValues(alpha: 0.18),
    ),
  );
}
