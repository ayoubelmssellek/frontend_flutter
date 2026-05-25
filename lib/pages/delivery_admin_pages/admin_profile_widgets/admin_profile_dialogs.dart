import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/pages/auth/change_password_page.dart';
import 'package:food_app/pages/auth/change_phone_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:image_picker/image_picker.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';

class AdminProfileDialogs {
  static void showUpdateProfileDialog(
    BuildContext context,
    Map<String, dynamic> userData,
    WidgetRef ref,
  ) {
    final user = userData['data'] ?? {};
    showDialog(
      context: context,
      builder: (context) => _UpdateProfileDialog(
        currentName: user['name'] ?? '',
        onSave: (name, avatar) async {
          if (name.isEmpty) {
            MessageHandler.showMessage(context, 'validation.name_required');
            return false;
          }

          try {
            final profileData = {
              'name': name,
              if (avatar != null) 'avatar': avatar,
            };

            // ✅ Use the result properly with ErrorMapper
            final result = await ref.read(
              updateProfileProvider(profileData).future,
            );

            if (result['success'] == true) {
              // ✅ Show success message using MessageHandler
              MessageHandler.showMessageFromResponse(context, result);
              return true;
            } else {
              // ✅ Show error message using MessageHandler
              MessageHandler.showMessageFromResponse(context, result);
              return false;
            }
          } catch (e) {
            // ✅ Handle exceptions with ErrorMapper
            if (e is DioException) {
              final errorKey = ErrorMapper.handleDioError(e);
              MessageHandler.showMessage(context, errorKey);
            } else {
              final errorKey = ErrorMapper.handleGenericError(e);
              MessageHandler.showMessage(context, errorKey);
            }
            return false;
          }
        },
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

    // Navigate to dedicated ChangePhonePage instead of showing dialog
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChangePhonePage(
          userId: userId,
          currentPhone: currentPhone.toString(),
          userRole: 'admin_delivery_driver',
        ),
      ),
    );
  }

  static void showLanguageDialog(BuildContext context) {
    final currentLocale = context.locale;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('admin_profile_page.language'.tr()),
        content: Text('admin_profile_page.change_app_language'.tr()),
        actions: [
          _buildLanguageOption(
            'العربية',
            const Locale('ar'),
            currentLocale,
            context,
          ),
          _buildLanguageOption(
            'English',
            const Locale('en'),
            currentLocale,
            context,
          ),
          _buildLanguageOption(
            'Français',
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
    Locale locale,
    Locale currentLocale,
    BuildContext context,
  ) {
    final isSelected = currentLocale.languageCode == locale.languageCode;

    return ListTile(
      title: Text(languageName),
      trailing: isSelected ? const Icon(Icons.check, color: Colors.blue) : null,
      onTap: () async {
        await context.setLocale(locale);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('locale', locale.languageCode);
        await const FlutterSecureStorage().write(
          key: 'app_language',
          value: locale.languageCode,
        );
        Navigator.pop(context);

        // ✅ Use MessageHandler for language change confirmation
        MessageHandler.showMessage(
          context,
          'common.language_changed_to',
          namedArgs: {'language': languageName},
        );
      },
    );
  }

  static void showContactSupport(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('admin_profile_page.contact_support'.tr()),
        content: Text(
          '${'admin_profile_page.customer_support'.tr()}\nEmail: contact.uniqque@gmail.com\nPhone: +212 609 054 399',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('common.close'.tr()),
          ),
        ],
      ),
    );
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
          // ✅ ADDED: SQL injection protection for feedback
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
              final sanitizedFeedback = _sanitizeInput(feedbackController.text);

              if (sanitizedFeedback.isEmpty) {
                MessageHandler.showMessage(
                  context,
                  'validation.feedback_required',
                );
                return;
              }

              Navigator.pop(context);
              // ✅ Use MessageHandler for feedback sent confirmation
              MessageHandler.showMessage(context, 'common.feedback_sent');
            },
            child: Text('admin_profile_page.send'.tr()),
          ),
        ],
      ),
    );
  }

  // ✅ ADDED: Helper method to sanitize input
  static String _sanitizeInput(String input) {
    String sanitized = input;

    // Remove dangerous HTML/JavaScript characters
    sanitized = sanitized
        .replaceAll('<', '')
        .replaceAll('>', '')
        .replaceAll('&', '')
        .replaceAll('"', '')
        .replaceAll("'", '')
        .replaceAll(';', '')
        .replaceAll('javascript:', '')
        .replaceAll('script', '')
        .replaceAll('onload', '')
        .replaceAll('onerror', '')
        .trim();

    // ✅ ADDED: SQL injection patterns
    final sqlPatterns = [
      RegExp(r'\bSELECT\s+\*', caseSensitive: false),
      RegExp(r'\bINSERT\s+INTO', caseSensitive: false),
      RegExp(r'\bUPDATE\s+\w+\s+SET', caseSensitive: false),
      RegExp(r'\bDELETE\s+FROM', caseSensitive: false),
      RegExp(r'\bDROP\s+(TABLE|DATABASE)', caseSensitive: false),
      RegExp(r'\bUNION\s+SELECT', caseSensitive: false),
      RegExp(r'OR\s+1\s*=\s*1', caseSensitive: false),
      RegExp(r'\bEXEC\s+', caseSensitive: false),
      RegExp(r'\bEXECUTE\s+', caseSensitive: false),
      RegExp(r'\bCREATE\s+', caseSensitive: false),
      RegExp(r'\bALTER\s+', caseSensitive: false),
      RegExp(r'\bTRUNCATE\s+', caseSensitive: false),
      RegExp(r'--', caseSensitive: false), // SQL comments
      RegExp(r'/\*.*\*/', caseSensitive: false), // SQL block comments
    ];

    for (final pattern in sqlPatterns) {
      sanitized = sanitized.replaceAll(pattern, '');
    }

    // Remove other potentially dangerous patterns
    final dangerousPatterns = [
      RegExp(r'<script.*?>.*?</script>', caseSensitive: false),
      RegExp(r'<\s*iframe.*?>', caseSensitive: false),
      RegExp(r'<\s*object.*?>', caseSensitive: false),
      RegExp(r'<\s*embed.*?>', caseSensitive: false),
      RegExp(r'<\s*applet.*?>', caseSensitive: false),
      RegExp(r'on\w+\s*=', caseSensitive: false), // Event handlers
    ];

    for (final pattern in dangerousPatterns) {
      sanitized = sanitized.replaceAll(pattern, '');
    }

    return sanitized;
  }
}

// Update Profile Dialog Class
class _UpdateProfileDialog extends StatefulWidget {
  final String currentName;
  final Future<bool> Function(String name, File? avatar) onSave;

  const _UpdateProfileDialog({required this.currentName, required this.onSave});

  @override
  State<_UpdateProfileDialog> createState() => _UpdateProfileDialogState();
}

class _UpdateProfileDialogState extends State<_UpdateProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  File? _selectedAvatar;
  bool _isLoading = false;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.currentName;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 80,
      );

      if (image != null) {
        setState(() {
          _selectedAvatar = File(image.path);
        });
      }
    } catch (e) {
      if (mounted) {
        // ✅ Use MessageHandler for image pick error
        MessageHandler.showMessage(context, 'error.image_pick_failed');
      }
    }
  }

  Future<void> _takePhoto() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 80,
      );

      if (image != null) {
        setState(() {
          _selectedAvatar = File(image.path);
        });
      }
    } catch (e) {
      if (mounted) {
        // ✅ Use MessageHandler for camera error
        MessageHandler.showMessage(context, 'error.camera_failed');
      }
    }
  }

  void _showImageSourceDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('admin_profile_page.choose_image_source'.tr()),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _pickImage();
            },
            child: Text('admin_profile_page.gallery'.tr()),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _takePhoto();
            },
            child: Text('admin_profile_page.camera'.tr()),
          ),
        ],
      ),
    );
  }

  void _removeAvatar() {
    setState(() {
      _selectedAvatar = null;
    });
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final name = _nameController.text.trim();
      final sanitizedName = _sanitizeName(name);

      final success = await widget.onSave(sanitizedName, _selectedAvatar);

      if (success && mounted) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ✅ ADDED: Helper method to sanitize name input
  String _sanitizeName(String name) {
    String sanitizedName = name;

    // Remove dangerous HTML/JavaScript characters
    sanitizedName = sanitizedName
        .replaceAll('<', '')
        .replaceAll('>', '')
        .replaceAll('&', '')
        .replaceAll('"', '')
        .replaceAll("'", '')
        .replaceAll(';', '')
        .replaceAll('javascript:', '')
        .replaceAll('script', '')
        .trim();

    // ✅ ADDED: SQL injection patterns
    final sqlPatterns = [
      RegExp(r'\bSELECT\s+\*', caseSensitive: false),
      RegExp(r'\bINSERT\s+INTO', caseSensitive: false),
      RegExp(r'\bUPDATE\s+\w+\s+SET', caseSensitive: false),
      RegExp(r'\bDELETE\s+FROM', caseSensitive: false),
      RegExp(r'\bDROP\s+(TABLE|DATABASE)', caseSensitive: false),
      RegExp(r'\bUNION\s+SELECT', caseSensitive: false),
      RegExp(r'OR\s+1\s*=\s*1', caseSensitive: false),
    ];

    for (final pattern in sqlPatterns) {
      sanitizedName = sanitizedName.replaceAll(pattern, '');
    }

    return sanitizedName;
  }

  @override
  Widget build(BuildContext context) {
    final hasSelectedAvatar = _selectedAvatar != null;

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'admin_profile_page.update_profile'.tr(),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),

              // Avatar Selection with camera option
              Center(
                child: Column(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.blue, width: 2),
                          ),
                          child: ClipOval(
                            child: hasSelectedAvatar
                                ? Image.file(
                                    _selectedAvatar!,
                                    width: 100,
                                    height: 100,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    color: Colors.grey.shade200,
                                    child: const Icon(
                                      Icons.admin_panel_settings,
                                      size: 40,
                                      color: Colors.grey,
                                    ),
                                  ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: Colors.blue,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: IconButton(
                              icon: const Icon(
                                Icons.camera_alt,
                                size: 14,
                                color: Colors.white,
                              ),
                              onPressed: _showImageSourceDialog,
                              padding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        if (hasSelectedAvatar)
                          Positioned(
                            top: 0,
                            right: 0,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1,
                                ),
                              ),
                              child: IconButton(
                                icon: const Icon(
                                  Icons.close,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                onPressed: _removeAvatar,
                                padding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'admin_profile_page.avatar_required'.tr(),
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Name Field with input sanitization
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'admin_profile_page.name'.tr(),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.person),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'admin_profile_page.name_required'.tr();
                  }

                  // ✅ ADDED: Check for dangerous patterns
                  final dangerousPatterns = [
                    RegExp(r'<script.*?>', caseSensitive: false),
                    RegExp(r'javascript:', caseSensitive: false),
                    RegExp(
                      r'\b(SELECT|INSERT|UPDATE|DELETE|DROP|UNION)\b',
                      caseSensitive: false,
                    ),
                  ];

                  for (final pattern in dangerousPatterns) {
                    if (pattern.hasMatch(value)) {
                      return 'validation.invalid_name'.tr();
                    }
                  }

                  // Check name length
                  if (value.trim().length < 2) {
                    return 'validation.name_min_length'.tr();
                  }

                  if (value.trim().length > 50) {
                    return 'validation.name_max_length'.tr();
                  }

                  return null;
                },
                // ✅ ADDED: Real-time input sanitization
                onChanged: (value) {
                  final sanitized = _sanitizeName(value);

                  if (value != sanitized) {
                    _nameController.text = sanitized;
                    _nameController.selection = TextSelection.fromPosition(
                      TextPosition(offset: sanitized.length),
                    );
                  }
                },
              ),
              const SizedBox(height: 24),

              // Buttons
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: _isLoading
                          ? null
                          : () => Navigator.pop(context),
                      child: Text('common.cancel'.tr()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _saveProfile,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text('common.save'.tr()),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
