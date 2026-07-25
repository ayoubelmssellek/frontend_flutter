// pages/admin/pending_delivery_men_page.dart
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/providers/delivery_admin_providers/admin_providers.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../models/delivery_man_model.dart';
import 'package:food_app/theme/app_colors.dart';

class PendingDeliveryMenPage extends ConsumerStatefulWidget {
  const PendingDeliveryMenPage({super.key});

  @override
  ConsumerState<PendingDeliveryMenPage> createState() =>
      _PendingDeliveryMenPageState();
}

class _PendingDeliveryMenPageState
    extends ConsumerState<PendingDeliveryMenPage> {
  final Set<int> _processingIds = {};

  String _statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return 'approved_delivery_men_page.status_approved'.tr();
      case 'pending':
        return 'approved_delivery_men_page.status_pending'.tr();
      case 'rejected':
        return 'approved_delivery_men_page.status_rejected'.tr();
      case 'unverified':
        return 'approved_delivery_men_page.status_unverified'.tr();
      case 'banned':
        return 'approved_delivery_men_page.status_banned'.tr();
      default:
        return status;
    }
  }

  Future<void> _approveDeliveryMan(DeliveryMan deliveryMan) async {
    setState(() {
      _processingIds.add(deliveryMan.id);
    });

    try {
      final repo = ref.read(adminRepositoryProvider);
      final result = await repo.approveDeliveryMan(deliveryMan.id);

      if (result['success'] == true && mounted) {
        // ✅ Success - extract message_key from backend response
        final messageKey = ErrorMapper.extractMessageKey(result);
        if (messageKey != null) {
          MessageHandler.showMessage(context, messageKey);
        } else {
          // Fallback to hardcoded success message
          MessageHandler.showMessage(
            context,
            'pending_delivery_men_page.approved_successfully',
          );
        }

        ref.invalidate(pendingDeliveryMenProvider);
        ref.invalidate(pendingDeliveryMenProvider);
      } else if (mounted) {
        // ✅ Error - extract error_key from backend response
        final errorKey = ErrorMapper.extractMessageKey(result);
        if (errorKey != null) {
          MessageHandler.showMessage(context, errorKey);
        } else {
          // Fallback to hardcoded error message
          MessageHandler.showMessage(
            context,
            'pending_delivery_men_page.failed_approve',
          );
        }
      }
    } on DioException catch (e) {
      // ✅ Handle Dio errors
      if (mounted) {
        final errorKey = ErrorMapper.handleDioError(e);
        MessageHandler.showMessage(context, errorKey);
      }
    } on SocketException {
      // ✅ Handle network errors
      if (mounted) {
        MessageHandler.showMessage(context, 'error.no_internet');
      }
    } catch (e) {
      // ✅ Handle any other errors
      if (mounted) {
        final errorKey = e.toString();
        if (errorKey.startsWith('error.') ||
            errorKey.startsWith('auth.errors.') ||
            errorKey.startsWith('admin.errors.')) {
          MessageHandler.showMessage(context, errorKey);
        } else {
          MessageHandler.showMessage(context, 'error.unknown');
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _processingIds.remove(deliveryMan.id);
        });
      }
    }
  }

  Future<void> _rejectDeliveryMan(DeliveryMan deliveryMan) async {
    setState(() {
      _processingIds.add(deliveryMan.id);
    });

    try {
      final repo = ref.read(adminRepositoryProvider);
      final result = await repo.rejectDeliveryMan(deliveryMan.id);

      if (result['success'] == true && mounted) {
        // ✅ Success - extract message_key from backend response
        final messageKey = ErrorMapper.extractMessageKey(result);
        if (messageKey != null) {
          MessageHandler.showMessage(context, messageKey);
        } else {
          // Fallback to hardcoded success message
          MessageHandler.showMessage(
            context,
            'pending_delivery_men_page.rejected',
          );
        }

        ref.invalidate(pendingDeliveryMenProvider);
        ref.invalidate(pendingDeliveryMenProvider);
      } else if (mounted) {
        // ✅ Error - extract error_key from backend response
        final errorKey = ErrorMapper.extractMessageKey(result);
        if (errorKey != null) {
          MessageHandler.showMessage(context, errorKey);
        } else {
          // Fallback to hardcoded error message
          MessageHandler.showMessage(
            context,
            'pending_delivery_men_page.failed_reject',
          );
        }
      }
    } on DioException catch (e) {
      // ✅ Handle Dio errors
      if (mounted) {
        final errorKey = ErrorMapper.handleDioError(e);
        MessageHandler.showMessage(context, errorKey);
      }
    } on SocketException {
      // ✅ Handle network errors
      if (mounted) {
        MessageHandler.showMessage(context, 'error.no_internet');
      }
    } catch (e) {
      // ✅ Handle any other errors
      if (mounted) {
        final errorKey = e.toString();
        if (errorKey.startsWith('error.') ||
            errorKey.startsWith('auth.errors.') ||
            errorKey.startsWith('admin.errors.')) {
          MessageHandler.showMessage(context, errorKey);
        } else {
          MessageHandler.showMessage(context, 'error.unknown');
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _processingIds.remove(deliveryMan.id);
        });
      }
    }
  }

  void _showFullSizeImage(String? imageUrl, String name) {
    final fullUrl = ImageHelper.getImageUrl(imageUrl);

    if (!ImageHelper.isValidUrl(fullUrl)) {
      MessageHandler.showMessage(
        context,
        'pending_delivery_men_page.no_image_available',
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(0),
        child: SizedBox(
          width: MediaQuery.of(context).size.width,
          height: MediaQuery.of(context).size.height,
          child: Stack(
            children: [
              // Full screen image with zoom capability
              InteractiveViewer(
                panEnabled: true,
                minScale: 0.5,
                maxScale: 3.0,
                child: Center(
                  child: CustomNetworkImage(
                    imageUrl: imageUrl,
                    width: MediaQuery.of(context).size.width,
                    height: MediaQuery.of(context).size.height,
                    fit: BoxFit.contain,
                    placeholder: 'avatar',
                  ),
                ),
              ),

              // Header with name and close button
              Positioned(
                top: MediaQuery.of(context).padding.top + 16,
                left: 16,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 24,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom close hint
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 20,
                left: 0,
                right: 0,
                child: Column(
                  children: [
                    const Icon(
                      Icons.zoom_out_map,
                      color: Colors.white54,
                      size: 32,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'pending_delivery_men_page.zoom_hint'.tr(),
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDeliveryManDetails(DeliveryMan deliveryMan) {
    final isProcessing = _processingIds.contains(deliveryMan.id);

    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        elevation: 10,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header with avatar and name
                  Row(
                    children: [
                      // Clickable avatar
                      GestureDetector(
                        onTap: () {
                          Navigator.pop(context);
                          _showFullSizeImage(
                            deliveryMan.avatar,
                            deliveryMan.name,
                          );
                        },
                        child: Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.blue.shade100,
                              width: 3,
                            ),
                          ),
                          child: ClipOval(
                            child: CustomNetworkImage(
                              imageUrl: deliveryMan.avatar,
                              width: 80,
                              height: 80,
                              fit: BoxFit.cover,
                              placeholder: 'avatar',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              deliveryMan.name,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.blueGrey,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              deliveryMan.phone,
                              style: const TextStyle(
                                fontSize: 16,
                                color: Colors.grey,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryDisabled.withOpacity(0.35),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.primaryDisabled,
                                ),
                              ),
                              child: Text(
                                _statusLabel(deliveryMan.status),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryActive,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Details section
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'pending_delivery_men_page.driver_information'.tr(),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.blueGrey,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildModernDetailItem(
                          'pending_delivery_men_page.phone'.tr(),
                          deliveryMan.phone,
                          Icons.phone,
                        ),
                        _buildModernDetailItem(
                          'pending_delivery_men_page.status'.tr(),
                          _statusLabel(deliveryMan.status),
                          Icons.badge,
                        ),
                        _buildModernDetailItem(
                          'pending_delivery_men_page.registered'.tr(),
                          _formatDate(deliveryMan.createdAt),
                          Icons.calendar_today,
                        ),
                        _buildModernDetailItem(
                          'pending_delivery_men_page.last_updated'.tr(),
                          _formatDate(deliveryMan.updatedAt),
                          Icons.update,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Action buttons
                  Text(
                    'pending_delivery_men_page.review_take_action'.tr(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'pending_delivery_men_page.review_description'.tr(),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                  ),

                  const SizedBox(height: 20),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isProcessing
                              ? null
                              : () {
                                  Navigator.pop(context);
                                  _showRejectConfirmation(deliveryMan);
                                },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: const BorderSide(color: Colors.red),
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.cancel, size: 20),
                          label: Text(
                            'pending_delivery_men_page.reject'.tr(),
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isProcessing
                              ? null
                              : () {
                                  Navigator.pop(context);
                                  _showApproveConfirmation(deliveryMan);
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 2,
                          ),
                          icon: isProcessing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_circle, size: 20),
                          label: Text(
                            isProcessing
                                ? 'pending_delivery_men_page.processing'.tr()
                                : 'pending_delivery_men_page.approve'.tr(),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  TextButton(
                    onPressed: isProcessing
                        ? null
                        : () => Navigator.pop(context),
                    child: Text(
                      'common.cancel'.tr(),
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModernDetailItem(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: Colors.blue.shade600),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.blueGrey,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showApproveConfirmation(DeliveryMan deliveryMan) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle,
                  color: Colors.green,
                  size: 36,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'pending_delivery_men_page.approve_driver_title'.tr(),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.green,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'pending_delivery_men_page.approve_confirmation'.tr(
                  namedArgs: {'name': deliveryMan.name},
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text('common.cancel'.tr()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _approveDeliveryMan(deliveryMan);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'pending_delivery_men_page.approve'.tr(),
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRejectConfirmation(DeliveryMan deliveryMan) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cancel, color: Colors.red, size: 36),
              ),
              const SizedBox(height: 16),
              Text(
                'pending_delivery_men_page.reject_driver_title'.tr(),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'pending_delivery_men_page.reject_confirmation'.tr(
                  namedArgs: {'name': deliveryMan.name},
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text('common.cancel'.tr()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _rejectDeliveryMan(deliveryMan);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'pending_delivery_men_page.reject'.tr(),
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingDeliveryMenAsync = ref.watch(pendingDeliveryMenProvider);

    return Scaffold(
      backgroundColor: greyBg,
      // appBar: AppBar(
      //   title: const Text(
      //     'Pending Delivery Drivers',
      //     style: TextStyle(
      //       fontWeight: FontWeight.bold,
      //       fontSize: 18,
      //     ),
      //   ),
      //   backgroundColor: Colors.blue,
      //   foregroundColor: Colors.white,
      //   elevation: 0,
      //   actions: [
      //     IconButton(
      //       icon: const Icon(Icons.refresh_rounded),
      //       onPressed: () => ref.invalidate(pendingDeliveryMenProvider),
      //       tooltip: 'Refresh',
      //     ),
      //   ],
      // ),
      body: pendingDeliveryMenAsync.when(
        loading: () => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                'pending_delivery_men_page.loading_men'.tr(),
                style: const TextStyle(fontSize: 16, color: Colors.grey),
              ),
            ],
          ),
        ),
        error: (error, stack) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.error_outline,
                    color: Colors.red,
                    size: 40,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'pending_delivery_men_page.no_pending_men'.tr(),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: Text(
                    error.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: () => ref.invalidate(pendingDeliveryMenProvider),
                  icon: const Icon(Icons.refresh),
                  label: Text('pending_delivery_men_page.retry'.tr()),
                ),
              ],
            ),
          );
        },
        data: (deliveryMen) {
          if (deliveryMen.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_circle_outline,
                      color: Colors.green,
                      size: 60,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'pending_delivery_men_page.all_clear'.tr(),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'pending_delivery_men_page.no_pending_drivers'.tr(),
                    style: const TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () => ref.invalidate(pendingDeliveryMenProvider),
                    icon: const Icon(Icons.refresh),
                    label: Text('pending_delivery_men_page.refresh'.tr()),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => ref.refresh(pendingDeliveryMenProvider.future),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: deliveryMen.length,
              itemBuilder: (context, index) {
                final deliveryMan = deliveryMen[index];

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: GestureDetector(
                        onTap: () => _showFullSizeImage(
                          deliveryMan.avatar,
                          deliveryMan.name,
                        ),
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.blue.shade100,
                              width: 2,
                            ),
                          ),
                          child: ClipOval(
                            child: CustomNetworkImage(
                              imageUrl: deliveryMan.avatar,
                              width: 50,
                              height: 50,
                              fit: BoxFit.cover,
                              placeholder: 'avatar',
                            ),
                          ),
                        ),
                      ),
                      title: Text(
                        deliveryMan.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            deliveryMan.phone,
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryDisabled.withOpacity(0.35),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.primaryDisabled),
                            ),
                            child: Text(
                              _statusLabel(deliveryMan.status),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryActive,
                              ),
                            ),
                          ),
                        ],
                      ),
                      trailing: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.chevron_right,
                          color: Colors.blue,
                        ),
                      ),
                      onTap: () {
                        _showDeliveryManDetails(deliveryMan);
                      },
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}
