import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/auth/change_password_page.dart';
import 'package:food_app/pages/auth/change_phone_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:image_picker/image_picker.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';

class AdminProfileDialogs {
  static void showUpdateProfileDialog(BuildContext context, Map<String, dynamic> userData, WidgetRef ref) {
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
        final result = await ref.read(updateProfileProvider(profileData).future);
        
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

  static void showChangePhoneDialog(BuildContext context, Map<String, dynamic> user, WidgetRef ref) {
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
          _buildLanguageOption('العربية', const Locale('ar'), currentLocale, context),
          _buildLanguageOption('English', const Locale('en'), currentLocale, context),
          _buildLanguageOption('Français', const Locale('fr'), currentLocale, context),
        ],
      ),
    );
  }

  static Widget _buildLanguageOption(String languageName, Locale locale, Locale currentLocale, BuildContext context) {
    final isSelected = currentLocale.languageCode == locale.languageCode;

    return ListTile(
      title: Text(languageName),
      trailing: isSelected ? const Icon(Icons.check, color: Colors.blue) : null,
      onTap: () async {
        await context.setLocale(locale);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('locale', locale.languageCode);
        Navigator.pop(context);
        
        // ✅ Use MessageHandler for language change confirmation
        MessageHandler.showMessage(context, 'common.language_changed_to', namedArgs: {
          'language': languageName,
        });
      },
    );
  }

  static void showContactSupport(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('admin_profile_page.contact_support'.tr()),
        content: Text('${'admin_profile_page.customer_support'.tr()}\nEmail: admin-support@foodapp.com\nPhone: +212 522 123 456'),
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
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('admin_profile_page.send_feedback'.tr()),
        content: TextField(
          decoration: InputDecoration(
            hintText: 'admin_profile_page.feedback_hint'.tr(),
            border: const OutlineInputBorder(),
          ),
          maxLines: 5,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('common.cancel'.tr()),
          ),
          TextButton(
            onPressed: () {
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

  static void showPrivacyPolicy(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('admin_profile_page.privacy_policy'.tr()),
        content: SingleChildScrollView(
          child: Text('admin_profile_page.privacy_policy_content'.tr()),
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
}

// Update Profile Dialog Class
class _UpdateProfileDialog extends StatefulWidget {
  final String currentName;
  final Future<bool> Function(String name, File? avatar) onSave;

  const _UpdateProfileDialog({
    required this.currentName,
    required this.onSave,
  });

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
      final success = await widget.onSave(
        _nameController.text.trim(),
        _selectedAvatar,
      );

      if (success && mounted) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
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
                                    child: const Icon(Icons.admin_panel_settings, size: 40, color: Colors.grey),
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
                              icon: const Icon(Icons.camera_alt, size: 14, color: Colors.white),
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
                                border: Border.all(color: Colors.white, width: 1),
                              ),
                              child: IconButton(
                                icon: const Icon(Icons.close, size: 12, color: Colors.white),
                                onPressed: _removeAvatar,
                                padding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'admin_profile_page.avatar_optional'.tr(),
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Name Field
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
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // Buttons
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: _isLoading ? null : () => Navigator.pop(context),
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