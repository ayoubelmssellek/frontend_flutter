import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:permission_handler/permission_handler.dart';

class NotificationPopupHelper {
  static void show(BuildContext context, WidgetRef ref) {
    // Color palette
    const Color primaryYellow = Color(0xFFCFC000);
    const Color secondaryRed = Color(0xFFC63232);
    const Color accentYellow = Color(0xFFFFD600);
    const Color black = Color(0xFF000000);
    const Color white = Color(0xFFFFFFFF);
    const Color greyText = Color(0xFF666666);

    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 0,
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          decoration: BoxDecoration(
            color: white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: black.withOpacity(0.1),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header with gradient
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [primaryYellow, accentYellow],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(24),
                    topRight: Radius.circular(24),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'notifications.settings_title'.tr(),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: black,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: black),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Content
              Padding(
                padding: const EdgeInsets.all(24),
                child: Consumer(
                  builder: (context, ref, child) {
                    final fcmManager = ref.watch(fcmManagerProvider);
                    return FutureBuilder<bool>(
                      future: fcmManager.areNotificationsEnabled(),
                      builder: (context, snapshot) {
                        final notificationsEnabled = snapshot.data ?? false;

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Status Card
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: notificationsEnabled
                                    ? Color(0xFFE8F5E9)
                                    : Color(0xFFFFF3E0),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: notificationsEnabled
                                      ? Color(0xFF4CAF50).withOpacity(0.2)
                                      : Color(0xFFFF9800).withOpacity(0.2),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: notificationsEnabled
                                          ? Color(0xFF4CAF50)
                                          : Color(0xFFFF9800),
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
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 16,
                                            color: notificationsEnabled
                                                ? Color(0xFF2E7D32)
                                                : Color(0xFFEF6C00),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          notificationsEnabled
                                              ? 'notifications.enabled_description'.tr()
                                              : 'notifications.disabled_description'.tr(),
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: greyText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),

                            // Enable/Disable Button
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: () async {
                                  final fcmManager = ref.read(fcmManagerProvider);

                                  if (notificationsEnabled) {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (context) => AlertDialog(
                                        title: Text(
                                          'notifications.disable_title'.tr(),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: black,
                                          ),
                                        ),
                                        content: Text(
                                          'notifications.disable_message'.tr(),
                                          style: TextStyle(color: greyText),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(context, false),
                                            child: Text(
                                              'common.cancel'.tr(),
                                              style: TextStyle(color: greyText),
                                            ),
                                          ),
                                          ElevatedButton(
                                            onPressed: () => Navigator.pop(context, true),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: secondaryRed,
                                              foregroundColor: white,
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                            ),
                                            child: Text('common.disable'.tr()),
                                          ),
                                        ],
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                      ),
                                    );

                                    if (confirmed == true) {
                                      await openAppSettings();
                                      if (context.mounted) {
                                        Navigator.pop(context);
                                      }
                                    }
                                  } else {
                                    await fcmManager.requestPermissions();
                                    final newStatus = await fcmManager.areNotificationsEnabled();

                                    if (!newStatus) {
                                      if (context.mounted) {
                                        await showDialog(
                                          context: context,
                                          builder: (context) => AlertDialog(
                                            title: Text(
                                              'notifications.enable_title'.tr(),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: black,
                                              ),
                                            ),
                                            content: Text(
                                              'notifications.enable_message'.tr(),
                                              style: TextStyle(color: greyText),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.pop(context),
                                                child: Text(
                                                  'common.cancel'.tr(),
                                                  style: TextStyle(color: greyText),
                                                ),
                                              ),
                                              ElevatedButton(
                                                onPressed: () async {
                                                  await openAppSettings();
                                                  Navigator.pop(context);
                                                  if (context.mounted) {
                                                    Navigator.pop(context);
                                                  }
                                                },
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: secondaryRed,
                                                  foregroundColor: white,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius: BorderRadius.circular(12),
                                                  ),
                                                ),
                                                child: Text('common.open_settings'.tr()),
                                              ),
                                            ],
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(16),
                                            ),
                                          ),
                                        );
                                      }
                                    } else {
                                      if (context.mounted) {
                                        Navigator.pop(context);
                                        MessageHandler.showMessage(
                                          context,
                                          'common.notifications_enabled',
                                        );
                                      }
                                    }
                                  }
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: notificationsEnabled ? secondaryRed : primaryYellow,
                                  foregroundColor: white,
                                  minimumSize: Size(double.infinity, 50),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 0,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      notificationsEnabled ? Icons.notifications_off : Icons.notifications_active,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      notificationsEnabled ? 'notifications.turn_off'.tr() : 'notifications.turn_on'.tr(),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Open System Settings Button
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: () async {
                                  await openAppSettings();
                                  if (context.mounted) {
                                    Navigator.pop(context);
                                  }
                                },
                                style: OutlinedButton.styleFrom(
                                  minimumSize: Size(double.infinity, 50),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  side: BorderSide(color: secondaryRed, width: 2),
                                  foregroundColor: secondaryRed,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.settings_rounded, size: 20),
                                    const SizedBox(width: 10),
                                    Text(
                                      'notifications.open_system_settings'.tr(),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            Text(
                              'notifications.settings_info'.tr(),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: greyText, fontSize: 13),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}