import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/pages/home/profile_page/profile_page_dialogs/delete_account_page.dart';
import 'package:food_app/pages/home/profile_page/widgets/section_widget.dart';
import 'package:food_app/pages/home/profile_page/widgets/feature_item.dart';

// Color Palette
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class AdvancedSettingsPage extends ConsumerStatefulWidget {
  final VoidCallback onAccountDeactivated;

  const AdvancedSettingsPage({
    super.key,
    required this.onAccountDeactivated,
  });

  @override
  ConsumerState<AdvancedSettingsPage> createState() => _AdvancedSettingsPageState();
}

class _AdvancedSettingsPageState extends ConsumerState<AdvancedSettingsPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: white,
      appBar: AppBar(
        title: Text(
          tr('advanced_settings.title'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: black,
          ),
        ),
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFCFC000), Color(0xFFFFD600)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(25.0),
              bottomRight: Radius.circular(25.0),
            ),
          ),
        ),
        toolbarHeight: kToolbarHeight + 15,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: black),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 20),
            
            // Warning Card
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_rounded, color: Colors.orange, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tr('advanced_settings.warning_text'),
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.orange.shade700,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Account Actions Section
            _buildAccountActionsSection(context),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountActionsSection(BuildContext context) {
    return SectionWidget(
      title: tr('advanced_settings.account_actions'),
      features: [
        FeatureItem(
          icon: Icons.pause_circle_outline,
          title: tr('advanced_settings.deactivate_account'),
          subtitle: tr('advanced_settings.deactivate_account_description'),
          onTap: () => _navigateToDeactivateAccount(context),
        ),
      ],
    );
  }

  void _navigateToDeactivateAccount(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DeactivateAccountPage(
          onAccountDeactivated: widget.onAccountDeactivated,
        ),
      ),
    );
  }
}