import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/pages/delivery_admin_pages/admin_profile_widgets/admin_profile_header.dart';
import 'package:food_app/pages/delivery_admin_pages/admin_profile_widgets/admin_profile_sections.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/tracking_provider.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_dialogs.dart';

class AdminProfileContent extends StatelessWidget {
  final Map<String, dynamic> userData;
  final bool isRefreshing;
  final Future<void> Function() onRefresh;
  final WidgetRef ref;

  const AdminProfileContent({
    super.key,
    required this.userData,
    required this.isRefreshing,
    required this.onRefresh,
    required this.ref,
  });

  void _logout(BuildContext context) {
    AppDialog.showLogout(
      context: context,
      title: 'profile_page.logout'.tr(),
      message: 'profile_page.logout_confirmation'.tr(),
      confirmLabel: 'profile_page.logout'.tr(),
      cancelLabel: 'common.cancel'.tr(),
      loadingLabel: 'profile_page.logging_out'.tr(),
      onLogout: () async {
        try {
          await ref.read(trackingControllerProvider.notifier).stopAllTracking(
                clearRemote: true,
                markPausedForReminder: true,
              );

          ref.read(myOrdersProvider.notifier).state = [];
          ref.read(availableOrdersProvider.notifier).state = [];

          final authRepo = ref.read(authRepositoryProvider);
          final result = await authRepo.logout();

          if (result['success'] == true) {
            final messageKey = ErrorMapper.extractMessageKey(result);
            if (messageKey != null && context.mounted) {
              MessageHandler.showMessage(context, messageKey);
            }
            return true;
          }

          final errorKey = ErrorMapper.extractMessageKey(result);
          if (errorKey != null && context.mounted) {
            MessageHandler.showMessage(context, errorKey);
          }
          return false;
        } on DioException catch (e) {
          if (context.mounted) {
            MessageHandler.showMessage(
              context,
              ErrorMapper.handleDioError(e),
            );
          }
          return false;
        } on SocketException {
          if (context.mounted) {
            MessageHandler.showMessage(context, 'error.no_internet');
          }
          return false;
        } catch (_) {
          if (context.mounted) {
            MessageHandler.showMessage(context, 'error.unknown');
          }
          return false;
        }
      },
      onSuccess: () {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.primary,
      backgroundColor: Colors.white,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                // Profile Header
                AdminProfileHeader(userData: userData),
                const SizedBox(height: 16),

                // Profile Sections
                AdminProfileSections(userData: userData, ref: ref),
                const SizedBox(height: 16),

                // Logout Button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _logout(context),
                      icon: const Icon(Icons.logout),
                      label: Text('profile_page.logout'.tr()),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Pull to refresh hint
                if (isRefreshing)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Refreshing...',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.arrow_downward,
                          size: 16,
                          color: Colors.grey,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'admin_profile_page.pull_to_refresh'.tr(),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
