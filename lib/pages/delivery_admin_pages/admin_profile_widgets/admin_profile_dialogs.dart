import 'package:flutter/material.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/services/language_selector.dart';
import 'package:food_app/pages/home/profile_page/profile_page_dialogs/contact_support_dialog.dart';
import 'package:easy_localization/easy_localization.dart';

class AdminProfileDialogs {
  static void showLanguageDialog(BuildContext context) {
    LanguageSelector.show(context);
  }

  static void showContactSupport(BuildContext context) {
    ContactSupportDialog.show(context);
  }

  static void showFeedback(BuildContext context) {
    final feedbackController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('admin_profile_page.send_feedback'.tr()),
        content: TextField(
          controller: feedbackController,
          decoration: InputDecoration(
            hintText: 'admin_profile_page.feedback_hint'.tr(),
            border: const OutlineInputBorder(),
          ),
          maxLines: 5,
          onChanged: (value) {
            String sanitized = _sanitizeInput(value);
            if (value != sanitized) {
              feedbackController.text = sanitized;
              feedbackController.selection = TextSelection.fromPosition(
                TextPosition(offset: sanitized.length),
              );
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('common.cancel'.tr()),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              MessageHandler.showMessage(
                context,
                'admin_profile_page.feedback_sent',
              );
            },
            child: Text('admin_profile_page.send'.tr()),
          ),
        ],
      ),
    );
  }

  static String _sanitizeInput(String value) {
    var sanitized = value
        .replaceAll('<', '')
        .replaceAll('>', '')
        .replaceAll('&', '')
        .replaceAll('"', '')
        .replaceAll("'", '')
        .replaceAll(';', '')
        .replaceAll('javascript:', '')
        .trim();

    final sqlPatterns = [
      RegExp(r'\bSELECT\s+\*', caseSensitive: false),
      RegExp(r'\bINSERT\s+INTO', caseSensitive: false),
      RegExp(r'\bUPDATE\s+\w+\s+SET', caseSensitive: false),
      RegExp(r'\bDELETE\s+FROM', caseSensitive: false),
      RegExp(r'\bDROP\s+TABLE', caseSensitive: false),
      RegExp(r'\bUNION\s+SELECT', caseSensitive: false),
      RegExp(r'OR\s+1\s*=\s*1', caseSensitive: false),
    ];

    for (final pattern in sqlPatterns) {
      sanitized = sanitized.replaceAll(pattern, '');
    }
    return sanitized;
  }
}
