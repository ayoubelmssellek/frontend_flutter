import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:food_app/theme/app_colors.dart';

/// App-wide type styles — matches the cart bottom button (16 / w500).
class AppTextStyles {
  AppTextStyles._();

  static String? get fontFamily => GoogleFonts.cairo().fontFamily;

  static TextTheme textTheme([TextTheme? base]) {
    final seed = GoogleFonts.cairoTextTheme(base);
    return seed.copyWith(
      displayLarge: seed.displayLarge?.copyWith(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 1.43,
        color: AppColors.ink,
      ),
      displayMedium: seed.displayMedium?.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w500,
        height: 1.18,
        letterSpacing: -0.44,
        color: AppColors.ink,
      ),
      displaySmall: seed.displaySmall?.copyWith(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        height: 1.43,
        color: AppColors.ink,
      ),
      headlineMedium: seed.headlineMedium?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.20,
        letterSpacing: -0.18,
        color: AppColors.ink,
      ),
      titleMedium: seed.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: AppColors.ink,
      ),
      titleSmall: seed.titleSmall?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        height: 1.25,
        color: AppColors.ink,
      ),
      bodyLarge: seed.bodyLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.5,
        color: AppColors.body,
      ),
      bodyMedium: seed.bodyMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.43,
        color: AppColors.body,
      ),
      bodySmall: seed.bodySmall?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.23,
        color: AppColors.muted,
      ),
      labelLarge: seed.labelLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        height: 1.25,
        color: AppColors.ink,
      ),
      labelMedium: seed.labelMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.29,
        color: AppColors.ink,
      ),
      labelSmall: seed.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        height: 1.18,
        color: AppColors.ink,
      ),
    );
  }

  /// Exact style used on the cart bottom CTA.
  static TextStyle get button => GoogleFonts.cairo(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        height: 1.25,
        color: AppColors.onPrimary,
      );

  static TextStyle cairo({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
    Color? color,
    double? height,
  }) {
    return GoogleFonts.cairo(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? AppColors.ink,
      height: height,
    );
  }
}
