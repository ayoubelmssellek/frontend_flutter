import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/home/profile_page/Advanced_settings_page.dart';
import 'package:food_app/pages/home/profile_page/profile_page_dialogs/delete_account_page.dart';
import 'package:food_app/utils/privacy_policy.dart';
import 'package:food_app/pages/auth/change_password_page.dart';
import 'package:food_app/pages/auth/change_phone_page.dart';
import 'package:food_app/pages/home/ClientOrdersPage.dart';
import 'package:food_app/pages/home/profile_page/client_profile_page.dart';
import 'package:food_app/pages/home/profile_page/widgets/feature_item.dart';
import 'package:food_app/pages/home/profile_page/widgets/section_widget.dart';
import 'package:food_app/providers/auth_providers.dart'
    hide profileStateProvider;
import 'package:food_app/services/language_selector.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/utils/notification_popup_helper.dart';
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import 'package:permission_handler/permission_handler.dart';

// Import the new dialog files
import '../profile_page_dialogs/update_profile_dialog.dart';
import '../profile_page_dialogs/help_center_dialog.dart';
import '../profile_page_dialogs/contact_support_dialog.dart';

class ClientProfile extends ConsumerStatefulWidget {
  final VoidCallback onLogout;
  final VoidCallback onRefresh;

  const ClientProfile({
    super.key,
    required this.onLogout,
    required this.onRefresh,
  });

  @override
  ConsumerState<ClientProfile> createState() => _ClientProfileState();
}

class _ClientProfileState extends ConsumerState<ClientProfile> {
  String _tr(String key, String fallback) {
    try {
      final translation = key.tr();
      return translation == key ? fallback : translation;
    } catch (e) {
      return fallback;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileStateProvider);

    // ✅ CHECK: Verify we still have valid user data
    if (profileState.userData == null) {
      // If userData is null but we're in ClientProfile, something went wrong
      return _buildErrorState(context);
    }

    final userData = profileState.userData!;


    return SingleChildScrollView(
      child: Column(
        children: [
          _buildUserHeader(context, userData),
          _buildAccountSection(context, userData),
          _buildSecuritySection(context, userData),
          _buildSettingsSection(context),
          _buildSupportSection(context),
          _buildAdvancedSettingsSection(context),
          _buildLogoutButton(context),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
   

// Update in client_profile.dart

// Replace the _buildDeleteAccountSection with this:
Widget _buildAdvancedSettingsSection(BuildContext context) {
  return SectionWidget(
    title: _tr('profile_page.advanced_settings', 'Advanced Settings'),
    features: [
      FeatureItem(
        icon: Icons.settings_applications_rounded,
        title: _tr('profile_page.advanced_settings', 'Advanced Settings'),
        subtitle: _tr(
          'profile_page.advanced_settings_description',
          'Data management and account actions',
        ),
        onTap: () => _navigateToAdvancedSettings(context),
      ),
    ],
  );
}

// Add this navigation method:
void _navigateToAdvancedSettings(BuildContext context) {
  // ✅ CHECK: Verify we still have valid user data
  if (!_checkTokenBeforeAction(context)) return;

  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => AdvancedSettingsPage(
        onAccountDeactivated: () {
          // After account is deactivated, logout
          widget.onLogout();
        },
      ),
    ),
  );
}

// In the build method, replace _buildDeleteAccountSection(context) with:
// _buildAdvancedSettingsSection(context),

// Add the import at the top:
// import 'package:food_app/pages/home/profile_page/advanced_settings_page.dart';

  // ✅ ADDED: Error state widget for when userData is null
  Widget _buildErrorState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.orange),
            const SizedBox(height: 20),
            Text(
              _tr("profile_page.session_expired", "Session Expired"),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _tr(
                "profile_page.please_login_again",
                "Your session has expired. Please login again to continue.",
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: () {
                // Refresh profile data
                widget.onRefresh();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 15,
                ),
              ),
              child: Text(_tr("profile_page.refresh", "Refresh")),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: widget.onLogout,
              child: Text(
                _tr("profile_page.logout", "Logout"),
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserHeader(BuildContext context, Map<String, dynamic> userData) {
return Container(
  width: double.infinity,
  decoration: const BoxDecoration(
    borderRadius: BorderRadius.only(
      bottomLeft: Radius.circular(25.0),
      bottomRight: Radius.circular(25.0),
    ),
  ),
  child: Stack(
    children: [
      // 🔹 Background Image - fills entire container
Positioned.fill(
  child: ClipRRect(
    borderRadius: const BorderRadius.only(
      bottomLeft: Radius.circular(25.0),
      bottomRight: Radius.circular(25.0),
    ),
    child: Transform.scale(
      scale: 1.2, // 🔹 Scale up (bigger number = bigger image)
      child: Image.asset(
        'assets/images/ramadandeign.png',
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        errorBuilder: (context, error, stackTrace) {
          return Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFFCFC000),
                  Color(0xFFFFD600),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(25.0),
                bottomRight: Radius.circular(25.0),
              ),
            ),
          );
        },
      ),
    ),
  ),
),
      
      // 🔹 Semi-transparent overlay (optional)
      Positioned.fill(
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.1),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(25.0),
              bottomRight: Radius.circular(25.0),
            ),
          ),
        ),
      ),
      
      // 🔹 Content with padding - defines the height
      Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipOval(
                child: CustomNetworkImage(
                  imageUrl: ImageHelper.getImageUrl(userData['avatar']),
                  width: 70,
                  height: 70,
                  fit: BoxFit.cover,
                  placeholder: 'avatar',
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      width: 70,
                      height: 70,
                      color: const Color(0xFFC63232),
                      child: const Center(
                        child: Icon(
                          Icons.person_rounded,
                          size: 30,
                          color: Colors.white,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    userData['name'] ?? 'No Name',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.phone_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        userData['number_phone'] ?? 'No Phone',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.white,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  ),
);
  }

  Widget _buildAccountSection(
    BuildContext context,
    Map<String, dynamic> userData,
  ) {
    return SectionWidget(
      title: _tr('profile_page.my_account', 'My Account'),
      features: [
        FeatureItem(
          icon: Icons.shopping_bag_rounded,
          title: _tr('profile_page.my_orders', 'My Orders'),
          subtitle: _tr(
            'profile_page.view_your_order_history',
            'View your order history',
          ),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ClientOrdersPage()),
            );
          },
        ),
        FeatureItem(
          icon: Icons.edit_rounded,
          title: _tr('profile_page.edit_profile', 'Edit Profile'),
          subtitle: _tr(
            'profile_page.update_your_profile_information',
            'Update your profile information',
          ),
          onTap: () => _showUpdateProfileDialog(context, userData),
        ),
      ],
    );
  }

  Widget _buildSecuritySection(
    BuildContext context,
    Map<String, dynamic> user,
  ) {
    return SectionWidget(
      title: _tr('profile_page.security', 'Security'),
      features: [
        FeatureItem(
          icon: Icons.lock_outline,
          title: _tr('profile_page.change_password', 'Change Password'),
          subtitle: _tr(
            'profile_page.update_your_password',
            'Update your account password',
          ),
          onTap: () => _showChangePasswordDialog(context),
        ),
        FeatureItem(
          icon: Icons.phone_android,
          title: _tr('profile_page.change_phone', 'Change Phone Number'),
          subtitle: _tr(
            'profile_page.update_your_phone',
            'Update your phone number',
          ),
          onTap: () => _showChangePhoneDialog(context, user),
        ),
      ],
    );
  }

  Widget _buildSettingsSection(BuildContext context) {
    return SectionWidget(
      title: _tr('profile_page.settings', 'Settings'),
      features: [
        LanguageSelector.build(context),
        FeatureItem(
      icon: Icons.notifications_rounded,
      title: _tr('profile_page.notifications', 'Notifications'),
      subtitle: _tr(
        'profile_page.manage_your_notifications',
        'Manage your notifications',
      ),
      onTap: () => NotificationPopupHelper.show(context, ref), // ✅ Use helper
    ),
        FeatureItem(
          icon: Icons.security_rounded,
          title: _tr('profile_page.privacy_policy', 'Privacy Policy'),
          subtitle: _tr(
            'profile_page.manage_your_account_security',
            'Manage your account security',
          ),
          onTap: () => _showPrivacyPolicy(context),
        ),
      ],
    );
  }



  Widget _buildSupportSection(BuildContext context) {
    return SectionWidget(
      title: _tr('profile_page.support', 'Support'),
      features: [
        // FeatureItem(
        //   icon: Icons.help_center_rounded,
        //   title: _tr('profile_page.help_center', 'Help Center'),
        //   subtitle: _tr('profile_page.get_help_and_faqs', 'Get help and FAQs'),
        //   onTap: () => _showHelpCenter(context),
        // ),
        FeatureItem(
          icon: Icons.support_agent_rounded,
          title: _tr('profile_page.contact_support', 'Contact Support'),
          subtitle: _tr(
            'profile_page.customer_support',
            '24/7 customer support',
          ),
          onTap: () => _showContactSupport(context),
        ),
      ],
    );
  }

  Widget _buildLogoutButton(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: widget.onLogout,
          icon: const Icon(Icons.logout_rounded),
          label: Text(
            _tr('profile_page.logout', 'Logout'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red.shade50,
            foregroundColor: Colors.red,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.red.shade200),
            ),
          ),
        ),
      ),
    );
  }
  

  // ✅ ADDED: Check token before showing dialogs
  bool _checkTokenBeforeAction(BuildContext context) {
    final profileState = ref.read(profileStateProvider);
    if (!profileState.isLoggedIn || profileState.userData == null) {
      MessageHandler.showMessage(
        context,
        'profile_page.session_expired_message',
      );
      return false;
    }
    return true;
  }

  void _showUpdateProfileDialog(
    BuildContext context,
    Map<String, dynamic> userData,
  ) {
    // ✅ CHECK: Verify we still have valid user data
    if (!_checkTokenBeforeAction(context)) return;

    showDialog(
      context: context,
      builder: (context) => UpdateProfileDialog(
        currentName: userData['name'] ?? '',
        currentAvatar: userData['avatar'],
        onSave: (name, avatar) async {
          if (name.isEmpty) {
            MessageHandler.showMessage(context, 'profile_page.name_required');
            return false;
          }

          try {
            final profileData = {
              'name': name,
              if (avatar != null) 'avatar': avatar,
            };

            final result = await ref.read(
              updateProfileProvider(profileData).future,
            );

            if (result['success'] == true) {
              // ✅ Use MessageHandler for success message
              MessageHandler.showMessageFromResponse(context, result);

              // ✅ Refresh profile data after update
              widget.onRefresh();
              return true;
            } else {
              // ✅ CHECK: If token error, handle it
              final errorKey = result['error_key']?.toString();
              final message = result['message']?.toString() ?? '';

              if (errorKey?.contains('unauthenticated') == true ||
                  message.toLowerCase().contains('token')) {
                MessageHandler.showMessage(
                  context,
                  'auth.errors.unauthenticated',
                );
                return false;
              }

              // ✅ Use MessageHandler for API error
              MessageHandler.showMessageFromResponse(context, result);
              return false;
            }
          } catch (e) {
            // ✅ CHECK: Handle token errors
            if (e is DioException) {
              final errorKey = ErrorMapper.handleDioError(e);

              if (errorKey.contains('unauthenticated')) {
                MessageHandler.showMessage(
                  context,
                  'auth.errors.unauthenticated',
                );
              } else {
                MessageHandler.showMessage(context, errorKey);
              }
            } else if (e.toString().toLowerCase().contains('token')) {
              MessageHandler.showMessage(
                context,
                'auth.errors.unauthenticated',
              );
            } else {
              // ✅ Use ErrorMapper for generic errors
              final errorKey = ErrorMapper.handleGenericError(e);
              MessageHandler.showMessage(context, errorKey);
            }
            return false;
          }
        },
      ),
    );
  }

  void _showChangePasswordDialog(BuildContext context) {
    // ✅ CHECK: Verify we still have valid user data
    if (!_checkTokenBeforeAction(context)) return;

    // Navigate to the ChangePasswordPage
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ChangePasswordPage()),
    );
  }

  void _showChangePhoneDialog(BuildContext context, Map<String, dynamic> user) {
    // ✅ CHECK: Verify we still have valid user data
    if (!_checkTokenBeforeAction(context)) return;

    final currentPhone = user['number_phone'] ?? '';
    final userId = user['id'] as int? ?? 0;
    final userRole = user['role_name']?.toString().toLowerCase() ?? 'client';

    // Navigate to dedicated ChangePhonePage instead of showing dialog
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangePhonePage(
          userId: userId,
          currentPhone: currentPhone,
          userRole: 'client',
        ),
      ),
    );
  }

  void _showHelpCenter(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const HelpCenterDialog(),
    );
  }

  void _showContactSupport(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const ContactSupportDialog(),
    );
  }
    void _showPrivacyPolicy(BuildContext context) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (context) => PrivacyPolicyPage(),
    ),
  );
}

  
}
