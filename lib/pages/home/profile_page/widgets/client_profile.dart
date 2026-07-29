import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/home/profile_page/Advanced_settings_page.dart';
import 'package:food_app/pages/home/profile_page/profile_page_dialogs/delete_account_page.dart';
import 'package:food_app/utils/privacy_policy.dart';
import 'package:food_app/pages/auth/edit_profile_page.dart';
import 'package:food_app/pages/home/ClientOrdersPage.dart';
import 'package:food_app/pages/service_requests/client_service_request_history_page.dart';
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
import '../profile_page_dialogs/help_center_dialog.dart';
import '../profile_page_dialogs/contact_support_dialog.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_chrome.dart';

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
            Icon(Icons.error_outline, size: 64, color: AppColors.primary),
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
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 15,
                ),
              ),
              child: Text(_tr("profile_page.refresh", "Refresh")),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout_rounded),
              label: Text(_tr("profile_page.logout", "Logout")),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 15,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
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
      padding: const EdgeInsets.all(20),
      decoration: AppChrome.homeHeaderDecoration,
      child: Row(
        children: [
          // Avatar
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
                    color: AppColors.primary,
                    child: Center(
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

          // User Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  userData['name'] ?? 'No Name',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.phone_rounded,
                      size: 14,
                      color: Colors.black87.withOpacity(0.7),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      userData['number_phone'] ?? 'No Phone',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.black87.withOpacity(0.7),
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
          icon: Icons.handshake_outlined,
          title: _tr('profile_page.my_requests', 'My Requests'),
          subtitle: _tr(
            'profile_page.view_your_service_requests',
            'Errands and custom driver requests',
          ),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ClientServiceRequestHistoryPage(),
              ),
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
          onTap: () => _openEditProfilePage(context, userData),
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
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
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

  void _openEditProfilePage(
    BuildContext context,
    Map<String, dynamic> userData,
  ) {
    if (!_checkTokenBeforeAction(context)) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfilePage(
          role: EditProfileRole.client,
          user: userData,
          onUpdated: widget.onRefresh,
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
    ContactSupportDialog.show(context);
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
