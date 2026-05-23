// ============================================
// 3. UPDATE DIALOG WIDGET
// ============================================
// File: widgets/update_dialog.dart

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:url_launcher/url_launcher.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class UpdateDialog extends StatelessWidget {
  final String latestVersion;
  final String updateUrl;
  final bool isForceUpdate;
  final String releaseNotes;

  const UpdateDialog({
    super.key,
    required this.latestVersion,
    required this.updateUrl,
    required this.isForceUpdate,
    required this.releaseNotes,
  });

  static void show(
    BuildContext context, {
    required String latestVersion,
    required String updateUrl,
    required bool isForceUpdate,
    required String releaseNotes,
  }) {
    showDialog(
      context: context,
      barrierDismissible: !isForceUpdate,
      builder: (context) => UpdateDialog(
        latestVersion: latestVersion,
        updateUrl: updateUrl,
        isForceUpdate: isForceUpdate,
        releaseNotes: releaseNotes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryYellow = Color(0xFFCFC000);
    const Color secondaryRed = Color(0xFFC63232);
    const Color white = Color(0xFFFFFFFF);
    const Color black = Color(0xFF000000);
    const Color greyText = Color(0xFF666666);
    const Color greyBg = Color(0xFFF8F8F8);

    return PopScope(
      canPop: !isForceUpdate,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [primaryYellow, Color(0xFFFFD600)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isForceUpdate ? Icons.system_update : Icons.update,
                  size: 40,
                  color: white,
                ),
              ),

              const SizedBox(height: 20),

              // Title
              Text(
                isForceUpdate
                    ? _tr('update_dialog.update_required', 'تحديث مطلوب')
                    : _tr('update_dialog.update_available', 'تحديث متاح'),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: black,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 12),

              // Version info
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_tr('update_dialog.version', 'الإصدار')} $latestVersion',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: secondaryRed,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Description
              Text(
                isForceUpdate
                    ? _tr(
                        'update_dialog.force_update_message',
                        'يجب تحديث التطبيق للمتابعة. هذا التحديث يحتوي على تحسينات مهمة وإصلاحات أمنية.',
                      )
                    : _tr(
                        'update_dialog.optional_update_message',
                        'يتوفر إصدار جديد من التطبيق مع ميزات جديدة وتحسينات.',
                      ),
                style: const TextStyle(
                  fontSize: 14,
                  color: greyText,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),

              // Release notes
              if (releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: greyBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('update_dialog.whats_new', 'ما الجديد'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: black,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        releaseNotes,
                        style: const TextStyle(
                          fontSize: 12,
                          color: greyText,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 24),

              // Update button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _launchUpdateUrl(updateUrl),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: secondaryRed,
                    foregroundColor: white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    _tr('update_dialog.update_now', 'تحديث الآن'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

              // Later button
              if (!isForceUpdate) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    _tr('update_dialog.maybe_later', 'ربما لاحقاً'),
                    style: const TextStyle(
                      color: greyText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _launchUpdateUrl(String url) async {
    try {
      final Uri uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {}
  }
}

class MaintenanceDialog extends StatelessWidget {
  final String message;

  const MaintenanceDialog({super.key, required this.message});

  static void show(BuildContext context, {required String message}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => MaintenanceDialog(message: message),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color primaryYellow = Color(0xFFCFC000);
    const Color secondaryRed = Color(0xFFC63232);
    const Color black = Color(0xFF000000);
    const Color greyText = Color(0xFF666666);
    final resolvedMessage = message.trim().isEmpty
        ? _tr(
            'maintenance_dialog.message',
            'The app is currently under maintenance. Please try again later.',
          )
        : message.trim();

    return PopScope(
      canPop: false,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.14),
                  shape: BoxShape.circle,
                  border: Border.all(color: primaryYellow.withOpacity(0.35)),
                ),
                child: const Icon(
                  Icons.engineering_rounded,
                  size: 38,
                  color: secondaryRed,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                _tr('maintenance_dialog.title', 'Maintenance Mode'),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: black,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                resolvedMessage,
                style: const TextStyle(
                  fontSize: 14,
                  color: greyText,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
