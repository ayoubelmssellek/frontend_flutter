import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

// Color Palette
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

/// Translation helper with fallback support
String orderTr(String key, String fallback) {
  try {
    final dynamic translated = key.tr();
    if (translated is String && translated.isNotEmpty && translated != key) {
      return translated;
    }
    return fallback;
  } catch (e) {
    return fallback;
  }
}
