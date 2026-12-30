import 'package:flutter/material.dart';

class WatchTheme {
  static const Color slateGray = Color(0xFF141417);
  static const Color border = Color(0xFF27272E);
  static const Color darkBackground = Color(0xFF09090B);
  static const Color neonMint = Color(0xFFC6F432);

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: darkBackground,
      colorScheme: const ColorScheme.dark(
        primary: neonMint,
        onPrimary: Color(0xFF0A0B08),
        surface: slateGray,
        outline: border,
      ),
    );
  }
}
