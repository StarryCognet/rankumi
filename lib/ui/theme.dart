import 'package:flutter/material.dart';

/// 番谱的视觉基调：墨色底、珊瑚橙强调、暖金点缀。
class AppColors {
  static const coral = Color(0xFFFF7A59);
  static const amber = Color(0xFFFFC857);
  static const ink = Color(0xFF0E0F12);
  static const inkSurface = Color(0xFF16181D);
  static const inkSurfaceAlt = Color(0xFF1E2128);
  static const inkLine = Color(0xFF2A2E37);
  static const paper = Color(0xFFF6F4EF);
  static const paperSurface = Color(0xFFFFFFFF);
  static const paperLine = Color(0xFFE6E1D8);
  static const text = Color(0xFFF2F3F5);
  static const textMuted = Color(0xFF9AA0AA);
  static const textDark = Color(0xFF1B1C1F);
}

const List<String> kCjkFallback = [
  'Microsoft YaHei',
  'PingFang SC',
  'Noto Sans CJK SC',
  'Noto Sans SC',
  'Source Han Sans SC',
  'sans-serif',
];

ThemeData buildAppTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.coral,
    brightness: brightness,
    primary: AppColors.coral,
    secondary: AppColors.amber,
    surface: dark ? AppColors.inkSurface : AppColors.paperSurface,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? AppColors.ink : AppColors.paper,
    fontFamilyFallback: kCjkFallback,
  );

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: dark ? AppColors.text : AppColors.textDark,
        fontFamilyFallback: kCjkFallback,
      ),
    ),
    cardTheme: CardThemeData(
      color: dark ? AppColors.inkSurface : AppColors.paperSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: dark ? AppColors.inkLine : AppColors.paperLine),
      ),
      margin: EdgeInsets.zero,
    ),
    dividerColor: dark ? AppColors.inkLine : AppColors.paperLine,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? AppColors.inkSurfaceAlt : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: dark ? AppColors.inkLine : AppColors.paperLine,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.coral, width: 1.4),
      ),
      hintStyle: TextStyle(color: dark ? AppColors.textMuted : Colors.black45),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.coral,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: dark ? AppColors.text : AppColors.textDark,
        side: BorderSide(color: dark ? AppColors.inkLine : AppColors.paperLine),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: dark ? AppColors.inkSurfaceAlt : Colors.white,
      selectedColor: AppColors.coral.withValues(alpha: 0.18),
      side: BorderSide(color: dark ? AppColors.inkLine : AppColors.paperLine),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: TextStyle(
        color: dark ? AppColors.text : AppColors.textDark,
        fontSize: 13,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? AppColors.inkSurfaceAlt : AppColors.textDark,
      contentTextStyle: TextStyle(
        color: dark ? AppColors.text : Colors.white,
        fontFamilyFallback: kCjkFallback,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: dark ? AppColors.inkSurfaceAlt : AppColors.textDark,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
    ),
  );
}
