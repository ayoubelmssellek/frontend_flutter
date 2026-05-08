import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/pages/delivery/delivery_profile_widgets/delivery_profile_header.dart';
import 'package:food_app/pages/delivery/delivery_profile_widgets/delivery_profile_sections.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/tracking_provider.dart';

import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/providers/auth_providers.dart';

class DeliveryProfileContent extends StatelessWidget {
  final Map<String, dynamic> userData;
  final bool isRefreshing;
  final Future<void> Function() onRefresh;
  final WidgetRef ref;

  const DeliveryProfileContent({
    super.key,
    required this.userData,
    required this.isRefreshing,
    required this.onRefresh,
    required this.ref,
  });

  void _logout(BuildContext context) {
    bool isLoading = false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text('delivery_profile_page.logout'.tr()),
            content: isLoading
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text('delivery_profile_page.logging_out'.tr()),
                    ],
                  )
                : Text('delivery_profile_page.logout_confirmation'.tr()),
            actions: isLoading
                ? []
                : [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text('common.cancel'.tr()),
                    ),
                    TextButton(
                      onPressed: () async {
                        setState(() => isLoading = true);

                        try {
                          await ref
                              .read(trackingControllerProvider.notifier)
                              .stopAllTracking(clearRemote: true);

                          ref.read(myOrdersProvider.notifier).state = [];
                          ref.read(availableOrdersProvider.notifier).state = [];

                          final authRepo = ref.read(authRepositoryProvider);
                          await authRepo.logout();

                          if (context.mounted) {
                            Navigator.pop(context); // Close dialog
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const LoginPage(),
                              ),
                              (route) => false,
                            );
                          }

                        }catch (e) {
                        if (context.mounted) {
                          Navigator.pop(context);
                          
                          // ✅ Use ErrorMapper for error handling
                          if (e is DioException) {
                            final errorKey = ErrorMapper.handleDioError(e);
                            MessageHandler.showMessage(context, errorKey);
                          } else {
                            final errorKey = ErrorMapper.handleGenericError(e);
                            MessageHandler.showMessage(context, errorKey);
                          }
                        }
                      }
                      },
                      child: Text('delivery_profile_page.logout'.tr()),
                    ),
                  ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: Colors.deepOrange,
      backgroundColor: Colors.white,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                // Profile Header
                DeliveryProfileHeader(userData: userData),
                const SizedBox(height: 16),

                // Profile Sections
                DeliveryProfileSections(userData: userData, ref: ref),
                const SizedBox(height: 16),

                // Logout Button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _logout(context),
                      icon: const Icon(Icons.logout),
                      label: Text('delivery_profile_page.logout'.tr()),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Pull to refresh hint
                if (isRefreshing)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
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
                            'delivery_profile_page.refreshing'.tr(),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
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
                          'delivery_profile_page.pull_to_refresh'.tr(),
                          style: const TextStyle(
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