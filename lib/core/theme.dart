import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// ألوان هوية مهنيفو: كحلي، تيتانيوم، أزرق كهربائي.
class AppColors {
  static const bg = Color(0xFF0A1428);
  static const bgDeep = Color(0xFF060D1E);
  static const card = Color(0x0FFFFFFF); // أبيض 6%
  static const border = Color(0x1AFFFFFF); // أبيض 10%
  static const divider = Color(0x0FFFFFFF);
  static const text = Color(0xFFEEF2F8);
  static const muted = Color(0xFF9AA6B8);
  static const titanium = Color(0xFFC9CED6);
  static const blue = Color(0xFF3D8BFF);
  static const blueSoft = Color(0xFF8DB8FF);
  static const green = Color(0xFF34D399);
  static const greenSoft = Color(0xFF6EE7B7);
  static const amber = Color(0xFFF5A623);
  static const violet = Color(0xFF9B8CFF);
  static const red = Color(0xFFFF9B8A);
  static const offDay = Color(0x59C9CED6); // تيتانيوم 35%
}

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.blue,
      onPrimary: Colors.white,
      secondary: AppColors.titanium,
      surface: Color(0xFF14203A),
      onSurface: AppColors.text,
      error: AppColors.red,
    ),
  );
  return base.copyWith(
    textTheme: GoogleFonts.ibmPlexSansArabicTextTheme(base.textTheme).apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.blue,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border),
      ),
    ),
  );
}
