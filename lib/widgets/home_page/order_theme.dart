import 'package:easy_localization/easy_localization.dart';

export 'package:food_app/theme/app_colors.dart';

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
