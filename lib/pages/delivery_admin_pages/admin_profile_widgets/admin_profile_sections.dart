import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/utils/privacy_policy.dart';
import 'package:food_app/pages/auth/edit_profile_page.dart';
import 'package:food_app/pages/delivery_admin_pages/admin_profile_widgets/admin_profile_dialogs.dart';
import 'package:food_app/providers/delivery_admin_providers/admin_profile_state.dart';
import 'package:food_app/theme/app_colors.dart';

class AdminProfileSections extends StatelessWidget {
  final Map<String, dynamic> userData;
  final WidgetRef ref;
  const AdminProfileSections({
    super.key,
    required this.userData,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildProfileManagementSection(context, userData),
        const SizedBox(height: 16),
        _buildSettingsSection(context),
      ],
    );
  }

  Widget _buildProfileManagementSection(
    BuildContext context,
    Map<String, dynamic> userData,
  ) {
    final user = userData['data'] ?? {};

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'admin_profile_page.profile_management'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade800,
              ),
            ),
          ),
          const Divider(height: 1),
          _buildMenuButton(
            'admin_profile_page.update_profile_info'.tr(),
            Icons.person_outline,
            Colors.blue,
            () {
              final nested = userData['data'];
              final profileUser = nested is Map<String, dynamic>
                  ? Map<String, dynamic>.from(nested)
                  : Map<String, dynamic>.from(userData);

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EditProfilePage(
                    role: EditProfileRole.admin,
                    user: profileUser,
                    onUpdated: () {
                      ref
                          .read(adminProfileStateProvider.notifier)
                          .refreshProfile();
                    },
                  ),
                ),
              );
            },
          ),
          _buildInfoItem(
            'admin_profile_page.full_name'.tr(),
            user['name'] ?? 'admin_profile_page.not_provided'.tr(),
          ),
          _buildInfoItem(
            'admin_profile_page.phone'.tr(),
            user['number_phone'] ?? 'admin_profile_page.not_provided'.tr(),
          ),
          _buildInfoItem(
            'admin_profile_page.role'.tr(),
            user['role_name']?.toString().replaceAll('_', ' ') ?? 'admin',
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsSection(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'admin_profile_page.settings'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade800,
              ),
            ),
          ),
          const Divider(height: 1),
          _buildMenuButton(
            'admin_profile_page.language'.tr(),
            Icons.language,
            Colors.blue,
            () => AdminProfileDialogs.showLanguageDialog(context),
          ),
          _buildMenuButton(
            'admin_profile_page.contact_support'.tr(),
            Icons.support_agent,
            Colors.blue,
            () => AdminProfileDialogs.showContactSupport(context),
          ),
          _buildMenuButton(
            'delivery_profile_sections.privacy_policy'.tr(),
            Icons.privacy_tip,
            Colors.green,
            () => _showPrivacyPolicy(context),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuButton(
    String title,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    );
  }

  Widget _buildInfoItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicy(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PrivacyPolicyPage()),
    );
  }
}
