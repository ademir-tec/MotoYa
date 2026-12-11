import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The MotoYa palette (CLAUDE.md), the same as the app.
abstract final class AppColors {
  static const action = Color(0xFFD9480F);
  static const brand = Color(0xFFD92D20);
  static const sos = Color(0xFFDC2626);
  static const positive = Color(0xFF0E7A62);
  static const notice = Color(0xFFFFF1C2);
  static const text = Color(0xFF15171C);
  static const muted = Color(0xFF6B7280);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF3F5F7);
  static const border = Color(0xFFE5E7EB);
  static const actionSoft = Color(0xFFFFEDE3);
  static const positiveSoft = Color(0xFFE6F4EF);
  static const sosSoft = Color(0xFFFDECEC);
}

ThemeData panelTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.action,
      primary: AppColors.action,
      surface: AppColors.surface,
      error: AppColors.sos,
    ),
    scaffoldBackgroundColor: AppColors.surfaceAlt,
  );
  final text = GoogleFonts.interTextTheme(base.textTheme)
      .apply(bodyColor: AppColors.text, displayColor: AppColors.text);
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: AppColors.border),
  );
  return base.copyWith(
    textTheme: text,
    dividerTheme: const DividerThemeData(color: AppColors.border, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: AppColors.action, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.action,
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.action),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
