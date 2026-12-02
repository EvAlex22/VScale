import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static bool dark = false;
  static Color get bgMain => dark ? const Color(0xFF0D1113) : const Color(0xFFF5F7FA);
  static Color get bgCard => dark ? const Color(0xFF191F23) : const Color(0xFFFFFFFF);
  static Color get textPrimary => dark ? const Color(0xFFF3F6F7) : const Color(0xFF1A2138);
  static Color get textSecondary => dark ? const Color(0xFFB5C0C5) : const Color(0xFF5A6B80);
  static Color get textMuted => dark ? const Color(0xFF91A0A8) : const Color(0xFF8E9AAF);
  static Color get textLabel => dark ? const Color(0xFFC1CBD0) : const Color(0xFF4A5568);
  static Color get blue => dark ? const Color(0xFF2DD4BF) : const Color(0xFF007E80);
  static Color get onBlue => dark ? const Color(0xFF0D1113) : Colors.white;
  static Color get blueLight => dark ? const Color(0x242DD4BF) : const Color(0x14007E80);
  static const green = Color(0xFF2ECC71);
  static const greenLight = Color(0x142ECC71);
  static const red = Color(0xFFE74C3C);
  static const redLight = Color(0x14E74C3C);
  static const yellow = Color(0xFFF1C40F);
  static const yellowLight = Color(0x14F1C40F);
  static const purple = Color(0xFF6C5CE7);
  static const purpleLight = Color(0x146C5CE7);
  static const greenDark = Color(0xFF27AE60);
  static const greenDarkLight = Color(0x1427AE60);
  static Color get borderLight => dark ? const Color(0xFF303B42) : const Color(0xFFE8ECF1);

  // Status colors matching Python classifications
  static Color statusColor(String color) {
    switch (color) {
      case 'success':
        return green;
      case 'primary':
        return greenDark;
      case 'warning':
        return yellow;
      case 'danger':
        return red;
      case 'info':
        return blue;
      default:
        return textMuted;
    }
  }

  static Color statusBgColor(String color) {
    switch (color) {
      case 'success':
        return greenLight;
      case 'primary':
        return greenDarkLight;
      case 'warning':
        return yellowLight;
      case 'danger':
        return redLight;
      case 'info':
        return blueLight;
      default:
        return bgMain;
    }
  }
}

class AppTheme {
  static final mode = ValueNotifier<ThemeMode>(ThemeMode.system);
  static Future<File> _modeFile() async => File('${(await getApplicationSupportDirectory()).path}/vscale_theme.txt');
  static Future<void> restoreMode() async {
    try {
      final file = await _modeFile();
      if (await file.exists()) {
        final name = await file.readAsString();
        mode.value = ThemeMode.values.firstWhere((m) => m.name == name, orElse: () => ThemeMode.system);
      }
    } catch (_) {}
  }
  static Future<void> setMode(ThemeMode value) async {
    mode.value = value;
    try {
      final file = await _modeFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(value.name);
    } catch (_) {}
  }
  static bool isDark(ThemeMode mode, Brightness brightness) =>
      mode == ThemeMode.dark ||
      (mode == ThemeMode.system && brightness == Brightness.dark);

  static ThemeData get lightTheme => build(false);
  static ThemeData get darkTheme => build(true);
  static ThemeData build(bool dark) {
    AppColors.dark = dark;
    final bodyTextStyle = GoogleFonts.inter();
    final displayTextStyle = GoogleFonts.inter();

    return ThemeData(
      useMaterial3: true,
      brightness: dark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: AppColors.bgMain,
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.blue, brightness: dark ? Brightness.dark : Brightness.light,
        primary: AppColors.blue,
        secondary: AppColors.green,
        error: AppColors.red,
        surface: AppColors.bgCard,
        onPrimary: dark ? const Color(0xFF0D1113) : Colors.white,
        onSecondary: Colors.white,
        onError: Colors.white,
        onSurface: AppColors.textPrimary,
      ),
      cardTheme: CardThemeData(
        color: AppColors.bgCard,
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.blue,
          foregroundColor: AppColors.onBlue,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.blue,
          side: BorderSide(color: AppColors.borderLight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.blue,
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.bgMain,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.inter(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.borderLight,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.bgMain,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: AppColors.blue, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: GoogleFonts.inter(
          color: AppColors.textLabel,
          fontSize: 14,
        ),
        hintStyle: GoogleFonts.inter(
          color: AppColors.textMuted,
          fontSize: 14,
        ),
      ),
      textTheme: TextTheme(
        displayLarge: displayTextStyle.copyWith(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
        ),
        displayMedium: displayTextStyle.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
        displaySmall: displayTextStyle.copyWith(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
        headlineLarge: displayTextStyle.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
        headlineMedium: displayTextStyle.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
        headlineSmall: displayTextStyle.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        titleLarge: bodyTextStyle.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        titleMedium: bodyTextStyle.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        titleSmall: bodyTextStyle.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
        bodyLarge: bodyTextStyle.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w400,
          color: AppColors.textPrimary,
        ),
        bodyMedium: bodyTextStyle.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: AppColors.textSecondary,
        ),
        bodySmall: bodyTextStyle.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: AppColors.textMuted,
        ),
        labelLarge: bodyTextStyle.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textLabel,
          letterSpacing: 0.5,
        ),
        labelMedium: bodyTextStyle.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.textLabel,
          letterSpacing: 0.5,
        ),
        labelSmall: bodyTextStyle.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: AppColors.textMuted,
          letterSpacing: 0.5,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: AppColors.bgCard,
        selectedItemColor: AppColors.blue,
        unselectedItemColor: AppColors.textMuted,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  }
}
