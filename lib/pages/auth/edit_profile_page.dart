import 'dart:io';

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/auth/change_password_page.dart';
import 'package:food_app/pages/auth/change_phone_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:image_picker/image_picker.dart';

enum EditProfileRole { client, deliveryDriver, admin }

/// Full-page profile editor (name + links for phone/password; image for drivers/admins).
class EditProfilePage extends ConsumerStatefulWidget {
  final EditProfileRole role;
  final Map<String, dynamic> user;
  final VoidCallback? onUpdated;

  const EditProfilePage({
    super.key,
    required this.role,
    required this.user,
    this.onUpdated,
  });

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _imagePicker = ImagePicker();

  File? _selectedAvatar;
  bool _isLoading = false;
  bool _removeAvatar = false;

  bool get _isDriver => widget.role == EditProfileRole.deliveryDriver;
  bool get _isAdmin => widget.role == EditProfileRole.admin;
  bool get _showAvatar => _isDriver || _isAdmin;

  String get _phoneRole {
    switch (widget.role) {
      case EditProfileRole.deliveryDriver:
        return 'delivery_driver';
      case EditProfileRole.admin:
        return 'admin_delivery_driver';
      case EditProfileRole.client:
        return 'client';
    }
  }

  String get _phone =>
      (widget.user['number_phone'] ?? widget.user['phone'] ?? '').toString();

  int get _userId {
    final id = widget.user['id'];
    if (id is int) return id;
    return int.tryParse(id?.toString() ?? '') ?? 0;
  }

  String? get _currentAvatarUrl {
    if (_isDriver || _isAdmin) {
      final driver = widget.user['delivery_driver'];
      if (driver is Map && driver['avatar'] != null) {
        return driver['avatar']?.toString();
      }
    }
    return widget.user['avatar']?.toString();
  }

  @override
  void initState() {
    super.initState();
    _nameController.text = (widget.user['name'] ?? '').toString();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _tr(String key, String fallback) {
    try {
      final t = key.tr();
      return t == key ? fallback : t;
    } catch (_) {
      return fallback;
    }
  }

  String _sanitizeName(String value) {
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
    return sanitized.trim();
  }

  Future<void> _pickFrom(ImageSource source) async {
    try {
      final image = await _imagePicker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 80,
      );
      if (image == null) return;
      setState(() {
        _selectedAvatar = File(image.path);
        _removeAvatar = false;
      });
    } catch (_) {
      if (!mounted) return;
      MessageHandler.showMessage(
        context,
        source == ImageSource.camera
            ? 'delivery_profile_page.camera_error'
            : 'delivery_profile_page.image_pick_error',
      );
    }
  }

  void _showImageSourceSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(_tr('delivery_profile_page.gallery', 'Gallery')),
              onTap: () {
                Navigator.pop(ctx);
                _pickFrom(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(_tr('delivery_profile_page.camera', 'Camera')),
              onTap: () {
                Navigator.pop(ctx);
                _pickFrom(ImageSource.camera);
              },
            ),
            if (_selectedAvatar != null ||
                (_currentAvatarUrl != null &&
                    _currentAvatarUrl!.isNotEmpty &&
                    !_removeAvatar))
              ListTile(
                leading: Icon(Icons.delete_outline, color: Colors.red.shade700),
                title: Text(
                  _tr('edit_profile_page.remove_photo', 'Remove photo'),
                  style: TextStyle(color: Colors.red.shade700),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _selectedAvatar = null;
                    _removeAvatar = true;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveNameAndPhoto() async {
    if (!_formKey.currentState!.validate()) return;

    final name = _sanitizeName(_nameController.text);
    if (name.isEmpty) {
      MessageHandler.showMessage(context, 'profile_page.name_required');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final profileData = <String, dynamic>{
        'name': name,
        if (_selectedAvatar != null) 'avatar': _selectedAvatar,
      };

      final Map<String, dynamic> result;
      if (_isDriver) {
        result = await ref.read(
          updateDeliveryProfileProvider(profileData).future,
        );
      } else {
        // Client and admin share /update-profile
        result = await ref.read(updateProfileProvider(profileData).future);
      }

      if (!mounted) return;

      if (result['success'] == true) {
        MessageHandler.showMessageFromResponse(context, result);
        widget.onUpdated?.call();
        Navigator.pop(context, true);
      } else {
        MessageHandler.showMessageFromResponse(context, result);
      }
    } catch (e) {
      if (!mounted) return;
      if (e is DioException) {
        MessageHandler.showMessage(context, ErrorMapper.handleDioError(e));
      } else {
        MessageHandler.showMessage(context, ErrorMapper.handleGenericError(e));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openChangePhone() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangePhonePage(
          userId: _userId,
          currentPhone: _phone,
          userRole: _phoneRole,
        ),
      ),
    );
  }

  void _openChangePassword() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ChangePasswordPage()),
    );
  }

  ImageProvider? _avatarProvider() {
    if (_selectedAvatar != null) return FileImage(_selectedAvatar!);
    if (_removeAvatar) return null;
    final url = _currentAvatarUrl;
    if (url == null || url.isEmpty) return null;
    return NetworkImage(ImageHelper.getImageUrl(url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppChrome.bar(
        title: Text(_tr('profile_page.update_profile', 'Update Profile')),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            if (_showAvatar) ...[
              _buildAvatarSection(),
              const SizedBox(height: 24),
            ],
            _sectionTitle(
              _tr('edit_profile_page.basic_info', 'Basic information'),
            ),
            const SizedBox(height: 10),
            _buildNameField(),
            const SizedBox(height: 24),
            _sectionTitle(
              _tr('edit_profile_page.account', 'Account'),
            ),
            const SizedBox(height: 10),
            _buildLinkTile(
              icon: Icons.phone_outlined,
              title: _tr('profile_page.change_phone', 'Change Phone Number'),
              subtitle: _phone.isEmpty
                  ? _tr('edit_profile_page.no_phone', 'Not set')
                  : _phone,
              onTap: _openChangePhone,
            ),
            const SizedBox(height: 10),
            _buildLinkTile(
              icon: Icons.lock_outline,
              title: _tr('profile_page.change_password', 'Change Password'),
              subtitle: _tr(
                'edit_profile_page.password_hint',
                'Update your account password',
              ),
              onTap: _openChangePassword,
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _saveNameAndPhoto,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: white,
                        ),
                      )
                    : Text(
                        _tr('common.save', 'Save'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
        color: Colors.grey.shade700,
      ),
    );
  }

  Widget _buildAvatarSection() {
    final provider = _avatarProvider();
    return Center(
      child: Column(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 52,
                backgroundColor: Colors.grey.shade200,
                backgroundImage: provider,
                child: provider == null
                    ? Icon(Icons.person, size: 52, color: Colors.grey.shade500)
                    : null,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Material(
                  color: AppColors.primary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _showImageSourceSheet,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.camera_alt, size: 18, color: white),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _showImageSourceSheet,
            child: Text(
              _tr('edit_profile_page.change_photo', 'Change photo'),
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNameField() {
    return Container(
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: TextFormField(
        controller: _nameController,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: _tr('profile_page.name', 'Name'),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          prefixIcon: Icon(Icons.person_outline, color: AppColors.primary),
        ),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return _tr('profile_page.name_required', 'Name required');
          }
          return null;
        },
        onChanged: (value) {
          final sanitized = _sanitizeName(value);
          if (value != sanitized) {
            _nameController.value = TextEditingValue(
              text: sanitized,
              selection: TextSelection.collapsed(offset: sanitized.length),
            );
          }
        },
      ),
    );
  }

  Widget _buildLinkTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: black,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Colors.grey.shade400),
            ],
          ),
        ),
      ),
    );
  }
}
