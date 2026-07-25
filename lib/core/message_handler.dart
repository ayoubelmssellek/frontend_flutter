// lib/core/message_handler.dart
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'error_mapper.dart';
import 'package:food_app/theme/app_colors.dart';

class MessageHandler {
  // 🔧 العرض الوحيد المطلوب للنظام الجديد
  static void showMessage(
    BuildContext context, 
    String messageKey, 
    {
      Map<String, String> namedArgs = const {},
    }
  ) {
    if (!context.mounted) return;
    
    // ✅ Clear any existing snackbars before showing new one
    ScaffoldMessenger.of(context).clearSnackBars();
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(messageKey.tr(namedArgs: namedArgs)),
        backgroundColor: _getColor(messageKey),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
  
  // 🔧 استخراج messageKey من أي response
  static String? extractMessageKey(Map<String, dynamic> response) {
    return ErrorMapper.extractMessageKey(response);
  }
  
  // 🔧 عرض رسالة من response مباشرة
  static void showMessageFromResponse(
    BuildContext context, 
    Map<String, dynamic> response,
    {
      Map<String, String> additionalNamedArgs = const {},
    }
  ) {
    final messageKey = extractMessageKey(response);
    if (messageKey != null && context.mounted) {
      // ✅ Extract namedArgs from response if available
      final Map<String, String> responseNamedArgs = {};
      
      // Check for namedArgs in response
      if (response['named_args'] is Map) {
        final args = response['named_args'] as Map;
        args.forEach((key, value) {
          if (key is String && value != null) {
            responseNamedArgs[key] = value.toString();
          }
        });
      }
      
      // Merge response namedArgs with additional ones
      final allNamedArgs = {
        ...responseNamedArgs,
        ...additionalNamedArgs,
      };
      
      showMessage(context, messageKey, namedArgs: allNamedArgs);
    }
  }
  
  static Color _getColor(String messageKey) {
    // ✅ Check if it's a Firebase error first
    if (messageKey.startsWith('firebase.')) {
      return Colors.red; // All Firebase errors are red
    }
    
    final type = ErrorMapper.getMessageType(messageKey);
    switch (type) {
      case 'success': return Colors.green;
      case 'warning': return AppColors.primary;
      case 'error': 
      case 'token_error': return Colors.red;
      default: return Colors.blue;
    }
  }
}