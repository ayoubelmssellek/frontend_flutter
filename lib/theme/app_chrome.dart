import 'package:flutter/material.dart';
import 'package:food_app/theme/app_colors.dart';

/// Shared Uniqque yellow chrome (app bars only — same as checkout).
class AppChrome {
  AppChrome._();

  static const Color brand = AppColors.appBar;

  static const LinearGradient appBarGradient = LinearGradient(
    colors: [AppColors.appBar, AppColors.appBarAccent],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static BoxDecoration get appBarDecoration => const BoxDecoration(
        gradient: appBarGradient,
      );

  static BoxDecoration get homeHeaderDecoration => BoxDecoration(
        color: brand,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      );

  /// Standard yellow app bar used across pages.
  static AppBar bar({
    required Widget title,
    List<Widget>? actions,
    Widget? leading,
    bool automaticallyImplyLeading = true,
    bool centerTitle = true,
    PreferredSizeWidget? bottom,
  }) {
    return AppBar(
      title: title is Text
          ? DefaultTextStyle.merge(
              style: const TextStyle(
                color: black,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
              child: title,
            )
          : title,
      leading: leading,
      actions: actions,
      automaticallyImplyLeading: automaticallyImplyLeading,
      centerTitle: centerTitle,
      elevation: 0,
      backgroundColor: brand,
      foregroundColor: black,
      iconTheme: const IconThemeData(color: black),
      bottom: bottom,
    );
  }
}