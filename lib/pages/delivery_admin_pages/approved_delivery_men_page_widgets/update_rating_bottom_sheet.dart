// pages/delivery_admin_pages/widgets/update_rating_bottom_sheet.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/providers/delivery_admin_providers/admin_providers.dart';
import 'package:food_app/theme/app_colors.dart';

class UpdateRatingBottomSheet extends ConsumerStatefulWidget {
  final int driverId;
  final double? currentRating;
  final Function(double) onRatingUpdated;

  const UpdateRatingBottomSheet({
    super.key,
    required this.driverId,
    required this.currentRating,
    required this.onRatingUpdated,
  });

  @override
  ConsumerState<UpdateRatingBottomSheet> createState() =>
      _UpdateRatingBottomSheetState();
}

class _UpdateRatingBottomSheetState
    extends ConsumerState<UpdateRatingBottomSheet> {
  final TextEditingController _ratingController = TextEditingController();
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _ratingController.text = widget.currentRating?.toStringAsFixed(1) ?? '0.0';
  }

  @override
  void dispose() {
    _ratingController.dispose();
    super.dispose();
  }

  Future<void> _updateRating() async {
    if (_ratingController.text.isEmpty) return;

    final newRating = double.tryParse(_ratingController.text);
    if (newRating == null || newRating < 0 || newRating > 5) {
      // Use MessageHandler for validation error
      MessageHandler.showMessage(context, 'validation.invalid_rating');
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      // Use the new provider that returns Map
      final result = await ref.read(
        updateDeliveryDriverAvgRatingProvider((
          driverId: widget.driverId,
          avgRating: newRating,
        )).future,
      );

      if (result['success'] == true && mounted) {
        // ✅ Success - extract message_key from backend response
        final messageKey = ErrorMapper.extractMessageKey(result);
        if (messageKey != null) {
          MessageHandler.showMessage(context, messageKey);
        } else {
          // Fallback to hardcoded success message
          MessageHandler.showMessage(context, 'admin.success.rating_updated');
        }

        widget.onRatingUpdated(newRating);
        Navigator.pop(context);
      } else if (mounted) {
        // ✅ Error - extract error_key from backend response
        final errorKey = ErrorMapper.extractMessageKey(result);
        if (errorKey != null) {
          MessageHandler.showMessage(context, errorKey);
        } else {
          // Fallback to hardcoded error message
          MessageHandler.showMessage(
            context,
            'admin.errors.rating_update_failed',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        // Handle any unexpected errors
        MessageHandler.showMessage(context, 'error.unknown');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 24,
        right: 24,
        top: 24,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.star, color: Colors.amber, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'update_rating_bottom_sheet.update_driver_rating'.tr(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueGrey,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.grey),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.info, color: Colors.amber, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'update_rating_bottom_sheet.current_rating'.tr(
                      namedArgs: {
                        'rating':
                            widget.currentRating?.toStringAsFixed(1) ?? '0.0',
                      },
                    ),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.blueGrey,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          TextField(
            controller: _ratingController,
            decoration: InputDecoration(
              labelText: 'common.new_rating'.tr(),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.primary),
              ),
              prefixIcon: Icon(Icons.edit, color: AppColors.primary),
              hintText: 'common.enter_rating'.tr(),
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 8),
          Text(
            'update_rating_bottom_sheet.rating_range_hint'.tr(),
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 32),

          SizedBox(
            width: double.infinity,
            height: 56,
            child: _isUpdating
                ? const Center(child: CircularProgressIndicator())
                : ElevatedButton(
                    onPressed: _updateRating,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                    ),
                    child: Text(
                      'update_rating_bottom_sheet.update_rating'.tr(),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
