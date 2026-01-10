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
    const Color goldColor = Color(0xFFCFC000);
    const Color bodyTextColor = Color(0xFF666666);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: goldColor,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _tr("privacy.app_bar", "Privacy Policy"),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- HEADER ---
            Text(
              _tr("privacy.main_title", "PRIVACY POLICY"),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.black),
            ),
            const SizedBox(height: 8),
            Text(
              _tr("privacy.last_updated", "Last updated December 17, 2025"),
              style: TextStyle(fontSize: 14, color: Colors.grey[600], fontStyle: FontStyle.italic),
            ),
            const Divider(height: 40, thickness: 1.5),

            // --- INTRO ---
            Text(
              _tr("privacy.intro_text", "This Privacy Notice for OramaDev (doing business as uniqque) (\"we,\" \"us,\" or \"our\"), describes how and why we might access, collect, store, use, and/or share (\"process\") your personal information when you use our services (\"Services\"), including when you:"),
              style: const TextStyle(fontSize: 15, height: 1.6, color: bodyTextColor),
            ),
            _buildBulletPoint(_tr("privacy.intro_bullet1", "Download and use our mobile application (uniqque), or any other application of ours that links to this Privacy Notice")),
            _buildBulletPoint(_tr("privacy.intro_bullet2", "Use uniqque - delivery app. Uniqque is a delivery application in Morocco designed to allow users to request and track delivery services. The app is intended for users in Morocco and focuses on providing a simple and secure delivery experience")),
            _buildBulletPoint(_tr("privacy.intro_bullet3", "Engage with us in other related ways, including any marketing or events")),
            
            const SizedBox(height: 20),
            _buildBoldText(_tr("privacy.qs_title", "Questions or concerns?")),
            Text(
              _tr("privacy.qs_body", "Reading this Privacy Notice will help you understand your privacy rights and choices. We are responsible for making decisions about how your personal information is processed. If you do not agree with our policies and practices, please do not use our Services. If you still have any questions or concerns, please contact us at oramadev.agency@gmail.com."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),

            // --- SUMMARY OF KEY POINTS ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.summary_title", "SUMMARY OF KEY POINTS")),
            Text(
              _tr("privacy.summary_intro", "This summary provides key points from our Privacy Notice, but you can find out more details about any of these topics by clicking the link following each key point or by using our table of contents below to find the section you are looking for."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor),
            ),
            
            _buildSummaryItem(
              _tr("privacy.sum_q1", "What personal information do we process?"),
              _tr("privacy.sum_a1", "When you visit, use, or navigate our Services, we may process personal information depending on how you interact with us and the Services, the choices you make, and the products and features you use.")
            ),
            
            _buildSummaryItem(
              _tr("privacy.sum_q2", "Do we process any sensitive personal information?"),
              _tr("privacy.sum_a2", "Some of the information may be considered \"special\" or \"sensitive\" in certain jurisdictions, for example your racial or ethnic origins, sexual orientation, and religious beliefs. We may process sensitive personal information when necessary with your consent or as otherwise permitted by applicable law.")
            ),
            
            _buildSummaryItem(
              _tr("privacy.sum_q3", "Do we collect any information from third parties?"),
              _tr("privacy.sum_a3", "We do not collect any information from third parties.")
            ),
            
            _buildSummaryItem(
              _tr("privacy.sum_q4", "How do we process your information?"),
              _tr("privacy.sum_a4", "We process your information to provide, improve, and administer our Services, communicate with you, for security and fraud prevention, and to comply with law. We may also process your information for other purposes with your consent.")
            ),
            
            _buildSummaryItem(
              _tr("privacy.sum_q5", "In what situations and with which parties do we share personal information?"),
              _tr("privacy.sum_a5", "We may share information in specific situations and with specific third parties.")
            ),
            
            _buildSummaryItem(
              _tr("privacy.sum_q6", "How do we keep your information safe?"),
              _tr("privacy.sum_a6", "We have adequate organizational and technical processes and procedures in place to protect your personal information. However, no electronic transmission over the internet or information storage technology can be guaranteed to be 100% secure.")
            ),
            
            _buildSummaryItem(
              _tr("privacy.sum_q7", "What are your rights?"),
              _tr("privacy.sum_a7", "Depending on where you are located geographically, the applicable privacy law may mean you have certain rights regarding your personal information.")
            ),
            
            _buildSummaryItem(
              _tr("privacy.sum_q8", "How do you exercise your rights?"),
              _tr("privacy.sum_a8", "The easiest way to exercise your rights is by visiting Accessible through the user profile section in the app, or by contacting us. We will consider and act upon any request in accordance with applicable data protection laws.")
            ),
            
            _buildSummaryItem(
              _tr("privacy.sum_q9", "Want to learn more about what we do with any information we collect?"),
              _tr("privacy.sum_a9", "Review the Privacy Notice in full.")
            ),

            // --- TABLE OF CONTENTS ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.toc_title", "TABLE OF CONTENTS")),
            _buildTOCItem(_tr("privacy.toc_1", "WHAT INFORMATION DO WE COLLECT?")),
            _buildTOCItem(_tr("privacy.toc_2", "HOW DO WE PROCESS YOUR INFORMATION?")),
            _buildTOCItem(_tr("privacy.toc_3", "WHEN AND WITH WHOM DO WE SHARE YOUR PERSONAL INFORMATION?")),
            _buildTOCItem(_tr("privacy.toc_4", "HOW LONG DO WE KEEP YOUR INFORMATION?")),
            _buildTOCItem(_tr("privacy.toc_5", "HOW DO WE KEEP YOUR INFORMATION SAFE?")),
            _buildTOCItem(_tr("privacy.toc_6", "WHAT ARE YOUR PRIVACY RIGHTS?")),
            _buildTOCItem(_tr("privacy.toc_7", "CONTROLS FOR DO-NOT-TRACK FEATURES")),
            _buildTOCItem(_tr("privacy.toc_8", "DO WE MAKE UPDATES TO THIS NOTICE?")),
            _buildTOCItem(_tr("privacy.toc_9", "HOW CAN YOU CONTACT US ABOUT THIS NOTICE?")),
            _buildTOCItem(_tr("privacy.toc_10", "HOW CAN YOU REVIEW, UPDATE, OR DELETE THE DATA WE COLLECT FROM YOU?")),
            _buildTOCItem(_tr("privacy.toc_11", "HOW TO DELETE YOUR ACCOUNT?")),

            // --- SECTION 1: WHAT INFORMATION DO WE COLLECT? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s1_title", "1. WHAT INFORMATION DO WE COLLECT?")),
            
            _buildBoldText(_tr("privacy.s1_sub1", "Personal information you disclose to us")),
            _buildInShort(_tr("privacy.s1_short1", "We collect personal information that you provide to us.")),
            Text(
              _tr("privacy.s1_body1", "We collect personal information that you voluntarily provide to us when you register on the Services, express an interest in obtaining information about us or our products and Services, when you participate in activities on the Services, or otherwise when you contact us."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            const SizedBox(height: 10),
            _buildBoldText(_tr("privacy.s1_sub2", "Personal Information Provided by You")),
            Text(
              _tr("privacy.s1_body2", "The personal information that we collect depends on the context of your interactions with us and the Services, the choices you make, and the products and features you use. The personal information we collect may include the following:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s1_item1", "phone numbers")),
            _buildBulletPoint(_tr("privacy.s1_item2", "passwords")),
            
            const SizedBox(height: 15),
            _buildBoldText(_tr("privacy.s1_sub3", "Sensitive Information")),
            Text(
              _tr("privacy.s1_body3", "When necessary, with your consent or as otherwise permitted by applicable law, we process the following categories of sensitive information:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s1_item3", "precise geolocation (user location for delivery and order tracking)")),
            
            const SizedBox(height: 15),
            _buildBoldText(_tr("privacy.s1_sub4", "Application Data")),
            Text(
              _tr("privacy.s1_body4", "If you use our application(s), we also may collect the following information if you choose to provide us with access or permission:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s1_item4", "Geolocation Information: We may request access or permission to track location-based information from your mobile device, either continuously or while you are using our mobile application(s), to provide certain location-based services. If you wish to change our access or permissions, you may do so in your device's settings.")),
            _buildBulletPoint(_tr("privacy.s1_item5", "Mobile Device Access: We may request access or permission to certain features from your mobile device, including your mobile device's camera, sms messages, location, and other features. If you wish to change our access or permissions, you may do so in your device's settings.")),
            _buildBulletPoint(_tr("privacy.s1_item6", "Push Notifications: We may request to send you push notifications regarding your account or certain features of the application(s). If you wish to opt out from receiving these types of communications, you may turn them off in your device's settings.")),
            
            Text(
              _tr("privacy.s1_body5", "This information is primarily needed to maintain the security and operation of our application(s), for troubleshooting, and for our internal analytics and reporting purposes."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            Text(
              _tr("privacy.s1_body6", "All personal information that you provide to us must be true, complete, and accurate, and you must notify us of any changes to such personal information."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            const SizedBox(height: 15),
            _buildBoldText(_tr("privacy.s1_sub5", "Information automatically collected")),
            _buildInShort(_tr("privacy.s1_short2", "Some information - such as your Internet Protocol (IP) address and/or browser and device characteristics — is collected automatically when you visit our Services.")),
            
            Text(
              _tr("privacy.s1_body7", "We automatically collect certain information when you visit, use, or navigate the Services. This information does not reveal your specific identity (like your name or contact information) but may include device and usage information, such as your IP address, browser and device characteristics, operating system, language preferences, referring URLs, device name, country, location, information about how and when you use our Services, and other technical information. This information is primarily needed to maintain the security and operation of our Services, and for our internal analytics and reporting purposes."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            Text(
              _tr("privacy.s1_body8", "The information we collect includes:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s1_item7", "Device Data: We collect device data such as information about your computer, phone, tablet, or other device you use to access the Services. Depending on the device used, this device data may include information such as your IP address (or proxy server), device and application identification numbers, location, browser type, hardware model, Internet service provider and/or mobile carrier, operating system, and system configuration information.")),

            // --- SECTION 2: HOW DO WE PROCESS YOUR INFORMATION? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s2_title", "2. HOW DO WE PROCESS YOUR INFORMATION?")),
            _buildInShort(_tr("privacy.s2_short", "We process your information to provide, improve, and administer our Services, communicate with you, for security and fraud prevention, and to comply with law. We may also process your information for other purposes with your consent.")),
            
            Text(
              _tr("privacy.s2_body1", "We process your personal information for a variety of reasons, depending on how you interact with our Services, including:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s2_item1", "To facilitate account creation and authentication and otherwise manage user accounts. We may process your information so you can create and log in to your account, as well as keep your account in working order.")),
            _buildBulletPoint(_tr("privacy.s2_item2", "To deliver and facilitate delivery of services to the user. We may process your information to provide you with the requested service.")),
            _buildBulletPoint(_tr("privacy.s2_item3", "To respond to user inquiries/offer support to users. We may process your information to respond to your inquiries and solve any potential issues you might have with the requested service.")),
            _buildBulletPoint(_tr("privacy.s2_item4", "To send administrative information to you. We may process your information to send you details about our products and services, changes to our terms and policies, and other similar information.")),
            _buildBulletPoint(_tr("privacy.s2_item5", "To protect our Services. We may process your information as part of our efforts to keep our Services safe and secure, including fraud monitoring and prevention.")),
            _buildBulletPoint(_tr("privacy.s2_item6", "To evaluate and improve our Services, products, marketing, and your experience. We may process your information when we believe it is necessary to identify usage trends, determine the effectiveness of our promotional campaigns, and to evaluate and improve our Services, products, marketing, and your experience.")),
            _buildBulletPoint(_tr("privacy.s2_item7", "To identify usage trends. We may process information about how you use our Services to better understand how they are being used so we can improve them.")),

            // --- SECTION 3: WHEN AND WITH WHOM DO WE SHARE YOUR PERSONAL INFORMATION? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s3_title", "3. WHEN AND WITH WHOM DO WE SHARE YOUR PERSONAL INFORMATION?")),
            _buildInShort(_tr("privacy.s3_short", "We may share information in specific situations described in this section and/or with the following third parties.")),
            
            _buildBoldText(_tr("privacy.s3_sub1", "Vendors, Consultants, and Other Third-Party Service Providers")),
            Text(
              _tr("privacy.s3_body1", "We may share your data with third-party vendors, service providers, contractors, or agents (\"third parties\") who perform services for us or on our behalf and require access to such information to do that work. We have contracts in place with our third parties, which are designed to help safeguard your personal information. This means that they cannot do anything with your personal information unless we have instructed them to do it. They will also not share your personal information with any organization apart from us. They also commit to protect the data they hold on our behalf and to retain it for the period we instruct."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            Text(
              _tr("privacy.s3_body2", "The third parties we may share personal information with are as follows:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s3_item1", "Cloud Computing Services\nGoogle Cloud Platform")),
            _buildBulletPoint(_tr("privacy.s3_item2", "Functionality and Infrastructure Optimization\nCloud Functions for Firebase")),
            _buildBulletPoint(_tr("privacy.s3_item3", "User Account Registration and Authentication\nFirebase Authentication")),
            _buildBulletPoint(_tr("privacy.s3_item4", "Web and Mobile Analytics\nGoogle Analytics for Firebase")),
            _buildBulletPoint(_tr("privacy.s3_item5", "Website Performance Monitoring\nFirebase Crash Reporting")),
            _buildBulletPoint(_tr("privacy.s3_item6", "Website Testing\nTestFlight")),
            
            Text(
              _tr("privacy.s3_body3", "We also may need to share your personal information in the following situations:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s3_item7", "Business Transfers. We may share or transfer your information in connection with, or during negotiations of, any merger, sale of company assets, financing, or acquisition of all or a portion of our business to another company.")),

            // --- SECTION 4: HOW LONG DO WE KEEP YOUR INFORMATION? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s4_title", "4. HOW LONG DO WE KEEP YOUR INFORMATION?")),
            _buildInShort(_tr("privacy.s4_short", "We keep your information for as long as necessary to fulfill the purposes outlined in this Privacy Notice unless otherwise required by law.")),
            
            Text(
              _tr("privacy.s4_body1", "We will only keep your personal information for as long as it is necessary for the purposes set out in this Privacy Notice, unless a longer retention period is required or permitted by law (such as tax, accounting, or other legal requirements). No purpose in this notice will require us keeping your personal information for longer than the period of time in which users have an account with us."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            Text(
              _tr("privacy.s4_body2", "When we have no ongoing legitimate business need to process your personal information, we will either delete or anonymize such information, or, if this is not possible (for example, because your personal information has been stored in backup archives), then we will securely store your personal information and isolate it from any further processing until deletion is possible."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),

            // --- SECTION 5: HOW DO WE KEEP YOUR INFORMATION SAFE? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s5_title", "5. HOW DO WE KEEP YOUR INFORMATION SAFE?")),
            _buildInShort(_tr("privacy.s5_short", "We aim to protect your personal information through a system of organizational and technical security measures.")),
            
            Text(
              _tr("privacy.s5_body1", "We have implemented appropriate and reasonable technical and organizational security measures designed to protect the security of any personal information we process. However, despite our safeguards and efforts to secure your information, no electronic transmission over the Internet or information storage technology can be guaranteed to be 100% secure, so we cannot promise or guarantee that hackers, cybercriminals, or other unauthorized third parties will not be able to defeat our security and improperly collect, access, steal, or modify your information. Although we will do our best to protect your personal information, transmission of personal information to and from our Services is at your own risk. You should only access the Services within a secure environment."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),

            // --- SECTION 6: WHAT ARE YOUR PRIVACY RIGHTS? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s6_title", "6. WHAT ARE YOUR PRIVACY RIGHTS?")),
            _buildInShort(_tr("privacy.s6_short", "You may review, change, or terminate your account at any time, depending on your country, province, or state of residence.")),
            
            _buildBoldText(_tr("privacy.s6_sub1", "Withdrawing your consent")),
            Text(
              _tr("privacy.s6_body1", "If we are relying on your consent to process your personal information, which may be express and/or implied consent depending on the applicable law, you have the right to withdraw your consent at any time. You can withdraw your consent at any time by contacting us by using the contact details provided in the section \"HOW CAN YOU CONTACT US ABOUT THIS NOTICE?\" below."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            Text(
              _tr("privacy.s6_body2", "However, please note that this will not affect the lawfulness of the processing before its withdrawal nor, when applicable law allows, will it affect the processing of your personal information conducted in reliance on lawful processing grounds other than consent."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            const SizedBox(height: 15),
            _buildBoldText(_tr("privacy.s6_sub2", "Account Information")),
            Text(
              _tr("privacy.s6_body3", "If you would at any time like to review or change the information in your account or terminate your account, you can:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s6_item1", "Log in to your account settings and update your user account.")),
            _buildBulletPoint(_tr("privacy.s6_item2", "For deleting his account must contact us using the contact information provided.")),
            
            Text(
              _tr("privacy.s6_body4", "Upon your request to terminate your account, we will deactivate or delete your account and information from our active databases. However, we may retain some information in our files to prevent fraud, troubleshoot problems, assist with any investigations, enforce our legal terms and/or comply with applicable legal requirements."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            Text(
              _tr("privacy.s6_body5", "If you have questions or comments about your privacy rights, you may email us at oramadev.agency@gmail.com."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),

            // --- SECTION 7: CONTROLS FOR DO-NOT-TRACK FEATURES ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s7_title", "7. CONTROLS FOR DO-NOT-TRACK FEATURES")),
            
            Text(
              _tr("privacy.s7_body1", "Most web browsers and some mobile operating systems and mobile applications include a Do-Not-Track (\"DNT\") feature or setting you can activate to signal your privacy preference not to have data about your online browsing activities monitored and collected. At this stage, no uniform technology standard for recognizing and implementing DNT signals has been finalized. As such, we do not currently respond to DNT browser signals or any other mechanism that automatically communicates your choice not to be tracked online. If a standard for online tracking is adopted that we must follow in the future, we will inform you about that practice in a revised version of this Privacy Notice."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),

            // --- SECTION 8: DO WE MAKE UPDATES TO THIS NOTICE? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s8_title", "8. DO WE MAKE UPDATES TO THIS NOTICE?")),
            _buildInShort(_tr("privacy.s8_short", "Yes, we will update this notice as necessary to stay compliant with relevant laws.")),
            
            Text(
              _tr("privacy.s8_body1", "We may update this Privacy Notice from time to time. The updated version will be indicated by an updated \"Revised\" date at the top of this Privacy Notice. If we make material changes to this Privacy Notice, we may notify you either by prominently posting a notice of such changes or by directly sending you a notification. We encourage you to review this Privacy Notice frequently to be informed of how we are protecting your information."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),

            // --- SECTION 9: HOW CAN YOU CONTACT US ABOUT THIS NOTICE? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s9_title", "9. HOW CAN YOU CONTACT US ABOUT THIS NOTICE?")),
            
            Text(
              _tr("privacy.s9_body1", "If you have questions or comments about this notice, you may email us at oramadev.agency@gmail.com or contact us by post at:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            const SizedBox(height: 15),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey[200]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_tr("privacy.s9_address1", "OramaDev"), style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(_tr("privacy.s9_address2", "dakhla")),
                  Text(_tr("privacy.s9_address3", "dakhla")),
                  Text(_tr("privacy.s9_address4", "Dakhlah, Western Sahara 73000")),
                  Text(_tr("privacy.s9_address5", "Могоссо")),
                ],
              ),
            ),

            // --- SECTION 10: HOW CAN YOU REVIEW, UPDATE, OR DELETE THE DATA WE COLLECT FROM YOU? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s10_title", "10. HOW CAN YOU REVIEW, UPDATE, OR DELETE THE DATA WE COLLECT FROM YOU?")),
            
            Text(
              _tr("privacy.s10_body1", "Based on the applicable laws of your country, you may have the right to request access to the personal information we collect from you, details about how we have processed it, correct inaccuracies, or delete your personal information. You may also have the right to withdraw your consent to our processing of your personal information. These rights may be limited in some circumstances by applicable law. To request to review, update, or delete your personal information, please visit: Accessible through the user profile section in the app."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),

            // --- NEW SECTION 11: HOW TO DELETE YOUR ACCOUNT? ---
            const SizedBox(height: 30),
            _buildSectionHeader(_tr("privacy.s11_title", "11. HOW TO DELETE YOUR ACCOUNT?")),
            
            _buildInShort(_tr("privacy.s11_short", "You can delete your account through the app settings with a 15-day grace period for recovery.")),
            
            _buildBoldText(_tr("privacy.s11_sub1", "Account Deletion Process")),
            Text(
              _tr("privacy.s11_body1", "To delete your account from uniqque, follow these steps:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s11_item1", "Open the uniqque app and log in to your account")),
            _buildBulletPoint(_tr("privacy.s11_item2", "Go to your profile or account settings")),
            _buildBulletPoint(_tr("privacy.s11_item3", "Tap on 'Account Settings' or 'Security'")),
            _buildBulletPoint(_tr("privacy.s11_item4", "Select 'Deactivate Account' option")),
            _buildBulletPoint(_tr("privacy.s11_item5", "Choose a reason for deactivation from the provided options")),
            _buildBulletPoint(_tr("privacy.s11_item6", "If you select 'Other', you can provide a custom reason")),
            _buildBulletPoint(_tr("privacy.s11_item7", "Confirm the deactivation when prompted")),
            
            const SizedBox(height: 15),
            _buildBoldText(_tr("privacy.s11_sub2", "15-Day Grace Period")),
            Text(
              _tr("privacy.s11_body2", "When you deactivate your account, we implement a 15-day grace period before permanent deletion. During this time:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s11_item8", "Your profile will be hidden from other users")),
            _buildBulletPoint(_tr("privacy.s11_item9", "You will not receive any notifications or emails from us")),
            _buildBulletPoint(_tr("privacy.s11_item10", "You can still restore your account by logging in within 15 days")),
            _buildBulletPoint(_tr("privacy.s11_item11", "After 15 days, your account and all associated data will be permanently deleted")),
            
            const SizedBox(height: 15),
            _buildBoldText(_tr("privacy.s11_sub3", "What Happens When You Delete Your Account")),
            Text(
              _tr("privacy.s11_body3", "When you delete your account:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s11_item12", "All your personal information will be removed from our active databases")),
            _buildBulletPoint(_tr("privacy.s11_item13", "Your order history and transaction data will be anonymized")),
            _buildBulletPoint(_tr("privacy.s11_item14", "Any saved addresses or payment methods will be deleted")),
            _buildBulletPoint(_tr("privacy.s11_item15", "You will no longer be able to access your account or any previous data")),
            
            const SizedBox(height: 15),
            _buildBoldText(_tr("privacy.s11_sub4", "Data Retention After Deletion")),
            Text(
              _tr("privacy.s11_body4", "We may retain some information for a limited time after account deletion for legal and operational reasons:"),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            _buildBulletPoint(_tr("privacy.s11_item16", "Transaction records may be kept for legal and tax compliance (typically 7 years)")),
            _buildBulletPoint(_tr("privacy.s11_item17", "Fraud prevention data may be retained to protect our services")),
            _buildBulletPoint(_tr("privacy.s11_item18", "Backup copies may exist temporarily until the next backup cycle")),
            
            Text(
              _tr("privacy.s11_body5", "This retained information will be used only for legal compliance, fraud prevention, and security purposes, not for any other commercial or marketing purposes."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            const SizedBox(height: 15),
            _buildBoldText(_tr("privacy.s11_sub5", "Need Help?")),
            Text(
              _tr("privacy.s11_body6", "If you encounter any issues while trying to delete your account or have questions about the process, please contact our support team at oramadev.agency@gmail.com. We're here to help and ensure your privacy rights are respected."),
              style: const TextStyle(fontSize: 15, color: bodyTextColor, height: 1.5),
            ),
            
            const SizedBox(height: 50),
          ],
        ),
      ),
    );
  }

  // --- UI Helper Methods ---

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black),
      ),
    );
  }

  Widget _buildBoldText(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black),
      ),
    );
  }

  Widget _buildInShort(String text) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blueGrey[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.blueGrey[100]!),
      ),
      child: Text(
        "In Short: $text",
        style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.blueGrey),
      ),
    );
  }

  Widget _buildBulletPoint(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 10, top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Text("• ", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 15, color: Color(0xFF666666), height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(String q, String a) {
    return Padding(
      padding: const EdgeInsets.only(top: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            q,
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black, fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            a,
            style: const TextStyle(color: Color(0xFF666666), fontSize: 14, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildTOCItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.blue,
          fontSize: 15,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }
}