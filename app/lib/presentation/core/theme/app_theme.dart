import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

abstract final class AppTheme {
  static const buttonRadius = 14.0;
  static const buttonHeight = 52.0;

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.action,
      onPrimary: Colors.white,
      primaryContainer: AppColors.actionSoft,
      onPrimaryContainer: AppColors.text,
      secondary: AppColors.brand,
      onSecondary: Colors.white,
      tertiary: AppColors.positive,
      onTertiary: Colors.white,
      error: AppColors.sos,
      onError: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      onSurfaceVariant: AppColors.textMuted,
      surfaceContainerLow: AppColors.surfaceAlt,
      surfaceContainer: AppColors.surfaceAlt,
      outline: AppColors.border,
      outlineVariant: AppColors.border,
    );

    final body = GoogleFonts.interTextTheme();
    TextStyle display(double size, FontWeight weight, double height) =>
        GoogleFonts.plusJakartaSans(
          fontSize: size,
          fontWeight: weight,
          height: height / size,
          color: AppColors.text,
          letterSpacing: -0.2,
        );

    final textTheme = body.copyWith(
      displaySmall: display(36, FontWeight.w800, 44),
      headlineLarge: display(28, FontWeight.w800, 36),
      headlineMedium: display(24, FontWeight.w700, 32),
      headlineSmall: display(20, FontWeight.w700, 28),
      titleLarge: display(18, FontWeight.w700, 24),
      bodyLarge: body.bodyLarge?.copyWith(
        fontSize: 16,
        height: 1.5,
        color: AppColors.text,
      ),
      bodyMedium: body.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.43,
        color: AppColors.text,
      ),
      bodySmall: body.bodySmall?.copyWith(
        fontSize: 12,
        height: 1.33,
        color: AppColors.textMuted,
      ),
      labelLarge: body.labelLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: body.labelMedium?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    );

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(buttonRadius),
    );
    const buttonSize = Size.fromHeight(buttonHeight);

    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.surface,
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.action,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.border,
          disabledForegroundColor: AppColors.textMuted,
          minimumSize: buttonSize,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.action,
          minimumSize: buttonSize,
          shape: buttonShape,
          side: const BorderSide(color: AppColors.action, width: 1.5),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.action,
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        hintStyle: textTheme.bodyLarge?.copyWith(color: AppColors.textMuted),
        border: inputBorder(AppColors.border),
        enabledBorder: inputBorder(AppColors.border),
        focusedBorder: inputBorder(AppColors.action, 1.5),
        errorBorder: inputBorder(AppColors.sos),
        focusedErrorBorder: inputBorder(AppColors.sos, 1.5),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
