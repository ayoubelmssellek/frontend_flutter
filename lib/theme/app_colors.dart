import 'package:flutter/material.dart';

/// Uniqque color system:
/// - Yellow → app bars only
/// - Red → CTAs, chips, prices, store/product actions
/// - Navy + cream → professional supporting colors
class AppColors {
  AppColors._();

  // ── App bar only ───────────────────────────────────────────
  static const Color appBar = Color(0xFFCFC000);
  static const Color appBarAccent = Color(0xFFFFD600);
  static const Color appBarDisabled = Color(0xFFF5EEC0);

  // ── Actions / CTAs (red) ───────────────────────────────────
  static const Color primary = Color(0xFFC63232);
  static const Color primaryActive = Color(0xFFA82828);
  static const Color primaryDisabled = Color(0xFFF0B4B4);
  static const Color secondary = Color(0xFFC63232);

  // ── Pro supporting colors ──────────────────────────────────
  /// Deep navy — depth, selected nav weight, dark chips
  static const Color navy = Color(0xFF1B2A4A);
  /// Warm cream — page floors, soft section fills
  static const Color cream = Color(0xFFF5F0E6);

  // Text
  static const Color ink = Color(0xFF222222);
  static const Color body = Color(0xFF3F3F3F);
  static const Color muted = Color(0xFF6A6A6A);
  static const Color mutedSoft = Color(0xFF929292);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color onAppBar = Color(0xFF222222);
  static const Color onDark = Color(0xFFFFFFFF);
  static const Color onNavy = Color(0xFFFFFFFF);
  static const Color starRating = Color(0xFF222222);
  static const Color legalLink = Color(0xFF428BFF);

  // Surfaces
  /// Page floor used on home + checkout — use for EVERY Scaffold.
  /// Do not use white / grey50 / #F8F8F8 as a page background.
  /// Keep white for cards, bottom nav, dialogs, and buttons only.
  static const Color pageBg = cream;
  static const Color canvas = Color(0xFFFFFFFF);
  static const Color surfaceSoft = cream;
  static const Color surfaceCard = Color(0xFFFFFFFF);
  static const Color surfaceStrong = Color(0xFFEDE8DF);

  // Borders
  static const Color hairline = Color(0xFFDDDDDD);
  static const Color hairlineSoft = Color(0xFFEBEBEB);
  static const Color borderStrong = Color(0xFFC1C1C1);

  // Semantic
  static const Color error = Color(0xFFC63232);
  static const Color errorHover = Color(0xFFB32505);
  static const Color success = Color(0xFF2F6F5E);
  static const Color info = Color(0xFF3B6EA5);
  static const Color warning = Color(0xFFD4A017);
  static const Color scrim = Color(0xFF000000);

  // Legacy aliases
  static const Color primaryYellow = appBar;
  static const Color secondaryRed = primary;
  static const Color accentYellow = appBarAccent;
  static const Color accent = appBarAccent;
  static const Color black = ink;
  static const Color white = canvas;
  static const Color greyBg = cream;
  static const Color greyText = muted;
  static const Color lightGrey = surfaceStrong;
}

const Color primaryYellow = AppColors.appBar;
const Color secondaryRed = AppColors.primary;
const Color accentYellow = AppColors.appBarAccent;
const Color black = AppColors.ink;
const Color white = AppColors.canvas;
const Color greyBg = AppColors.pageBg;
const Color greyText = AppColors.muted;
const Color lightGrey = AppColors.surfaceStrong;
