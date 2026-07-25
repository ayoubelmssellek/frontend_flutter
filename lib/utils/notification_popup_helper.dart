import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_dialogs.dart';
import 'package:food_app/theme/app_radii.dart';
import 'package:food_app/theme/app_text_styles.dart';

class NotificationPopupHelper {
  static void show(BuildContext context, WidgetRef ref) {
    AppDialog.show(
      context: context,
      title: 'notifications.settings_title'.tr(),
      icon: Icons.notifications_rounded,
      content: Consumer(
        builder: (context, ref, child) {
          final fcmManager = ref.watch(fcmManagerProvider);
          return FutureBuilder<bool>(
            future: fcmManager.areNotificationsEnabled(),
            builder: (context, snapshot) {
              final notificationsEnabled = snapshot.data ?? false;

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: notificationsEnabled
                          ? AppColors.success.withOpacity(0.1)
                          : AppColors.cream,
                      borderRadius: AppRadii.smAll,
                      border: Border.all(
                        color: notificationsEnabled
                            ? AppColors.success.withOpacity(0.25)
                            : AppColors.hairline,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: notificationsEnabled
                                ? AppColors.success
                                : AppColors.navy,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            notificationsEnabled
                                ? Icons.notifications_active
                                : Icons.notifications_off,
                            color: white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                notificationsEnabled
                                    ? 'notifications.enabled'.tr()
                                    : 'notifications.disabled'.tr(),
                                style: AppTextStyles.cairo(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                notificationsEnabled
                                    ? 'notifications.enabled_description'.tr()
                                    : 'notifications.disabled_description'.tr(),
                                style: AppTextStyles.cairo(
                                  fontSize: 13,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: AppDialogButton(
                      label: notificationsEnabled
                          ? 'notifications.turn_off'.tr()
                          : 'notifications.turn_on'.tr(),
                      onPressed: () async {
                        final fcmManager = ref.read(fcmManagerProvider);

                        if (notificationsEnabled) {
                          final confirmed = await AppDialog.confirm(
                            context: context,
                            title: 'notifications.disable_title'.tr(),
                            message: 'notifications.disable_message'.tr(),
                            confirmLabel: 'common.disable'.tr(),
                            cancelLabel: 'common.cancel'.tr(),
                            destructive: true,
                            icon: Icons.notifications_off_rounded,
                          );

                          if (confirmed == true) {
                            await openAppSettings();
                            if (context.mounted) Navigator.pop(context);
                          }
                        } else {
                          await fcmManager.requestPermissions();
                          final newStatus =
                              await fcmManager.areNotificationsEnabled();

                          if (!newStatus) {
                            if (!context.mounted) return;
                            final openSettings = await AppDialog.confirm(
                              context: context,
                              title: 'notifications.enable_title'.tr(),
                              message: 'notifications.enable_message'.tr(),
                              confirmLabel: 'common.open_settings'.tr(),
                              cancelLabel: 'common.cancel'.tr(),
                              icon: Icons.settings_rounded,
                            );
                            if (openSettings == true) {
                              await openAppSettings();
                              if (context.mounted) Navigator.pop(context);
                            }
                          } else if (context.mounted) {
                            Navigator.pop(context);
                            MessageHandler.showMessage(
                              context,
                              'common.notifications_enabled',
                            );
                          }
                        }
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
