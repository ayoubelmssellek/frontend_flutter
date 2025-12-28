import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  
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
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFFCFC000),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _tr("guest_profile_page.Privacy_Policy", "Privacy Policy"),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tr("guest_profile_page.Privacy_Policy", "Privacy Policy"),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _tr("guest_profile_page.Read_our_privacy_policy_to_understand_how_we_protect_and_use_your_data",
                  "Read our privacy policy to understand how we protect and use your data."),
              style: const TextStyle(
                fontSize: 16,
                color: Color(0xFF666666),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 30),
            
            // Add your privacy policy content here
            _buildSection(
              _tr("privacy_policy.section1_title", "1. Information We Collect"),
              _tr("privacy_policy.section1_content", "We collect information that you provide directly to us, including your name, email address, and other contact details."),
            ),
            _buildSection(
              _tr("privacy_policy.section2_title", "2. How We Use Your Information"),
              _tr("privacy_policy.section2_content", "We use the information we collect to provide, maintain, and improve our services."),
            ),
            _buildSection(
              _tr("privacy_policy.section3_title", "3. Data Security"),
              _tr("privacy_policy.section3_content", "We implement appropriate security measures to protect your personal information."),
            ),
            // Add more sections as needed
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: const TextStyle(
              fontSize: 15,
              color: Color(0xFF666666),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}