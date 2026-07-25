import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/pages/home/profile_page/widgets/feature_item.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_dialogs.dart';
import 'package:food_app/theme/app_radii.dart';
import 'package:food_app/theme/app_text_styles.dart';

class LanguageSelector {
  static FeatureItem build(BuildContext context) {
    final currentLocale = context.locale;

    return FeatureItem(
      icon: Icons.language_rounded,
      title: 'common.language'.tr(),
      subtitle: _getLanguageName(currentLocale),
      onTap: () => show(context),
    );
  }

  static String _getLanguageName(Locale locale) {
    switch (locale.languageCode) {
      case 'ar':
        return 'العربية';
      case 'en':
        return 'English';
      case 'fr':
        return 'Français';
      default:
        return 'English';
    }
  }

  /// Same language dialog for client, driver, and admin.
  static void show(BuildContext context) {
    final currentLocale = context.locale;

    AppDialog.show(
      context: context,
      title: 'common.select_language'.tr(),
      icon: Icons.language_rounded,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildLanguageOption(
            'العربية',
            'Arabic',
            const Locale('ar'),
            currentLocale,
            context,
          ),
          const SizedBox(height: 12),
          _buildLanguageOption(
            'English',
            'English',
            const Locale('en'),
            currentLocale,
            context,
          ),
          const SizedBox(height: 12),
          _buildLanguageOption(
            'Français',
            'French',
            const Locale('fr'),
            currentLocale,
            context,
          ),
        ],
      ),
    );
  }

  static Widget _buildLanguageOption(
    String languageName,
    String englishName,
    Locale locale,
    Locale currentLocale,
    BuildContext context,
  ) {
    final isSelected = currentLocale.languageCode == locale.languageCode;

    return Material(
      color: isSelected ? AppColors.cream : AppColors.surfaceStrong,
      borderRadius: AppRadii.smAll,
      child: InkWell(
        borderRadius: AppRadii.smAll,
        onTap: () async {
          await _changeLanguage(context, locale, languageName);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: AppRadii.smAll,
            border: Border.all(
              color: isSelected ? AppColors.primary : AppColors.hairline,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primary.withOpacity(0.12)
                      : AppColors.canvas,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _getLanguageIcon(locale.languageCode),
                  size: 20,
                  color: isSelected ? AppColors.primary : AppColors.navy,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      languageName,
                      style: AppTextStyles.cairo(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      englishName,
                      style: AppTextStyles.cairo(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check_rounded, color: white, size: 16),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _getLanguageIcon(String languageCode) {
    switch (languageCode) {
      case 'ar':
        return Icons.translate_rounded;
      case 'en':
        return Icons.language_rounded;
      case 'fr':
        return Icons.menu_book_rounded;
      default:
        return Icons.public_rounded;
    }
  }

  static Future<void> _changeLanguage(
    BuildContext context,
    Locale locale,
    String languageName,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('locale', locale.languageCode);
      await const FlutterSecureStorage().write(
        key: 'app_language',
        value: locale.languageCode,
      );

      await context.setLocale(locale);

      if (context.mounted) {
        Navigator.pop(context);
        MessageHandler.showMessage(
          context,
          'common.language_changed_to',
          namedArgs: {'language': languageName},
        );
      }
    } catch (e) {
      if (context.mounted) {
        MessageHandler.showMessage(
          context,
          'settings_page.language_change_failed',
        );
      }
    }
  }
}
