import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_dialogs.dart';
import 'package:food_app/theme/app_radii.dart';
import 'package:food_app/theme/app_text_styles.dart';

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
    if (!context.mounted) return;
    showDialog(
      context: context,
      barrierDismissible: !isForceUpdate,
      barrierColor: AppColors.scrim.withOpacity(0.45),
      builder: (context) => UpdateDialog(
        latestVersion: latestVersion,
        updateUrl: updateUrl,
        isForceUpdate: isForceUpdate,
        releaseNotes: releaseNotes,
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

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !isForceUpdate,
      child: AppDialog(
        title: isForceUpdate
            ? _tr('update_dialog.update_required', 'تحديث مطلوب')
            : _tr('update_dialog.update_available', 'تحديث متاح'),
        icon: isForceUpdate ? Icons.system_update : Icons.update,
        showClose: !isForceUpdate,
        barrierDismissible: !isForceUpdate,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: AppRadii.smAll,
                border: Border.all(color: AppColors.hairline),
              ),
              child: Text(
                '${_tr('update_dialog.version', 'الإصدار')} $latestVersion',
                style: AppTextStyles.cairo(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 16),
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
              style: AppTextStyles.cairo(
                fontSize: 14,
                color: AppColors.muted,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            if (releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: AppRadii.smAll,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tr('update_dialog.whats_new', 'ما الجديد'),
                      style: AppTextStyles.cairo(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      releaseNotes,
                      style: AppTextStyles.cairo(
                        fontSize: 12,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (!isForceUpdate)
            AppDialogButton(
              label: _tr('update_dialog.maybe_later', 'ربما لاحقاً'),
              variant: AppDialogButtonVariant.secondary,
              onPressed: () => Navigator.pop(context),
            ),
          AppDialogButton(
            label: _tr('update_dialog.update_now', 'تحديث الآن'),
            onPressed: () => _launchUpdateUrl(updateUrl),
          ),
        ],
      ),
    );
  }
}

class MaintenanceDialog extends StatelessWidget {
  final String message;

  const MaintenanceDialog({super.key, required this.message});

  static void show(BuildContext context, {required String message}) {
    if (!context.mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: AppColors.scrim.withOpacity(0.45),
      builder: (context) => MaintenanceDialog(message: message),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolvedMessage = message.trim().isEmpty
        ? _tr(
            'maintenance_dialog.message',
            'The app is currently under maintenance. Please try again later.',
          )
        : message.trim();

    return PopScope(
      canPop: false,
      child: AppDialog(
        title: _tr('maintenance_dialog.title', 'Maintenance Mode'),
        icon: Icons.engineering_rounded,
        showClose: false,
        barrierDismissible: false,
        content: Text(
          resolvedMessage,
          style: AppTextStyles.cairo(
            fontSize: 14,
            color: AppColors.muted,
            height: 1.5,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
