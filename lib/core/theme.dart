import 'package:flutter/material.dart';

/// ألوان ثابتة لا تتغير بين الوضعين.
class AppColors {
  static const blue = Color(0xFF3D8BFF);
  static const amber = Color(0xFFF5A623);
  static const violet = Color(0xFF9B8CFF);
  static const green = Color(0xFF34D399);
  static const offDay = Color(0x59C9CED6);
}

/// لوحة ألوان مهنيفو للوضعين الليلي والنهاري.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.dark,
    required this.bg,
    required this.bgDeep,
    required this.card,
    required this.border,
    required this.divider,
    required this.text,
    required this.muted,
    required this.sub,
    required this.blueSoft,
    required this.greenSoft,
    required this.amberSoft,
    required this.red,
    required this.navBg,
    required this.track,
    required this.barIdle,
    required this.onAccent,
  });

  final bool dark;
  final Color bg, bgDeep, card, border, divider, text, muted, sub;
  final Color blueSoft, greenSoft, amberSoft, red, navBg, track, barIdle, onAccent;

  Color get blue => AppColors.blue;
  Color get green => AppColors.green;
  Color get amber => AppColors.amber;
  Color get violet => AppColors.violet;

  static const darkPalette = Palette(
    dark: true,
    bg: Color(0xFF0A1428),
    bgDeep: Color(0xFF060D1E),
    card: Color(0x0FFFFFFF),
    border: Color(0x1AFFFFFF),
    divider: Color(0x0FFFFFFF),
    text: Color(0xFFEEF2F8),
    muted: Color(0xFF9AA6B8),
    sub: Color(0xFFC9CED6),
    blueSoft: Color(0xFF8DB8FF),
    greenSoft: Color(0xFF6EE7B7),
    amberSoft: Color(0xFFE9C98F),
    red: Color(0xFFFF9B8A),
    navBg: Color(0xE016223C),
    track: Color(0x14FFFFFF),
    barIdle: Color(0x73C9CED6),
    onAccent: Color(0xFF0A1428),
  );

  static const lightPalette = Palette(
    dark: false,
    bg: Color(0xFFF2F4F8),
    bgDeep: Color(0xFFE9EDF4),
    card: Color(0xFFFFFFFF),
    border: Color(0x140E1A33),
    divider: Color(0x0F0E1A33),
    text: Color(0xFF0E1A33),
    muted: Color(0xFF5B6779),
    sub: Color(0xFF4A5568),
    blueSoft: Color(0xFF1D5FD6),
    greenSoft: Color(0xFF047857),
    amberSoft: Color(0xFF9A5B00),
    red: Color(0xFFC53030),
    navBg: Color(0xF0FFFFFF),
    track: Color(0x140E1A33),
    barIdle: Color(0x330E1A33),
    onAccent: Color(0xFFFFFFFF),
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) => t < 0.5 ? this : (other as Palette? ?? this);
}

extension PaletteX on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;
}

const kFont = 'IBMPlexSansArabic';

ThemeData buildTheme(Palette p) {
  final base = ThemeData(
    fontFamily: 'IBMPlexSansArabic',
    brightness: p.dark ? Brightness.dark : Brightness.light,
    useMaterial3: true,
    scaffoldBackgroundColor: p.bg,
    colorScheme: (p.dark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
      primary: AppColors.blue,
      onPrimary: Colors.white,
      secondary: p.sub,
      surface: p.dark ? const Color(0xFF14203A) : Colors.white,
      onSurface: p.text,
      error: p.red,
    ),
  );
  return base.copyWith(
    extensions: [p],
    textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text, fontFamily: 'IBMPlexSansArabic'),
    appBarTheme: AppBarTheme(backgroundColor: Colors.transparent, elevation: 0, foregroundColor: p.text, scrolledUnderElevation: 0),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.blue,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFamily: kFont),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.border)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: const TextStyle(fontFamily: kFont, fontWeight: FontWeight.w600)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        textStyle: const TextStyle(fontFamily: kFont, fontWeight: FontWeight.w600),
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(contentTextStyle: TextStyle(fontFamily: kFont, color: Colors.white)),
    tooltipTheme: const TooltipThemeData(textStyle: TextStyle(fontFamily: kFont, color: Colors.white, fontSize: 12)),
    dialogTheme: DialogThemeData(backgroundColor: p.dark ? const Color(0xFF14203A) : Colors.white),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.dark ? const Color(0xFF111C33) : Colors.white),
  );
}
