import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/auth/change_password_page.dart';
import 'package:food_app/pages/auth/change_phone_page.dart';
import 'package:food_app/pages/auth/edit_profile_page.dart';
import 'package:food_app/pages/auth/forgot_password_page.dart';
import 'package:food_app/services/language_selector.dart';
import 'package:food_app/pages/home/profile_page/profile_page_dialogs/contact_support_dialog.dart';
import 'package:easy_localization/easy_localization.dart';

class ProfileDialogs {
  static void showUpdateProfileDialog(
    BuildContext context,
    Map<String, dynamic> userData,
    WidgetRef ref,
  ) {
    final nested = userData['data'];
    final profileUser = nested is Map<String, dynamic>
        ? Map<String, dynamic>.from(nested)
        : Map<String, dynamic>.from(userData);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfilePage(
          role: EditProfileRole.deliveryDriver,
          user: profileUser,
        ),
      ),
    );
  }

  static void navigateToChangePasswordPage(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ChangePasswordPage()),
    );
  }

  static void showChangePhoneDialog(
    BuildContext context,
    Map<String, dynamic> user,
    WidgetRef ref,
  ) {
    final currentPhone = user['number_phone'] ?? '';
    final userId = user['id'] as int? ?? 0;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChangePhonePage(
          userId: userId,
          currentPhone: currentPhone.toString(),
          userRole: 'delivery_driver',
        ),
      ),
    );
  }

  static void showForgotPasswordDialog(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ForgotPasswordPage()),
    );
  }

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
        title: Text('delivery_profile_page.send_feedback'.tr()),
        content: TextField(
          controller: feedbackController,
          decoration: InputDecoration(
            hintText: 'delivery_profile_page.feedback_hint'.tr(),
            border: const OutlineInputBorder(),
          ),
          maxLines: 5,
          onChanged: (value) {
            String sanitized = value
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
                'delivery_profile_page.feedback_sent',
              );
            },
            child: Text('delivery_profile_page.send'.tr()),
          ),
        ],
      ),
    );
  }
}
