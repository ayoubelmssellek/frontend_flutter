import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/providers/auth_providers.dart';

// Color Palette
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class DeactivateAccountPage extends ConsumerStatefulWidget {
  final VoidCallback onAccountDeactivated;

  const DeactivateAccountPage({
    super.key,
    required this.onAccountDeactivated,
  });

  @override
  ConsumerState<DeactivateAccountPage> createState() => _DeactivateAccountPageState();
}

class _DeactivateAccountPageState extends ConsumerState<DeactivateAccountPage> {
  String? _selectedReason;
  final TextEditingController _customReasonController = TextEditingController();
  bool _isDeactivating = false;
  bool _showCustomInput = false;

  final List<String> _predefinedReasons = [
    'deactivate_account.reason_not_using',
    'deactivate_account.reason_privacy_concerns',
    'deactivate_account.reason_found_alternative',
    'deactivate_account.reason_too_expensive',
    'deactivate_account.reason_bad_experience',
    'deactivate_account.reason_technical_issues',
    'deactivate_account.reason_taking_break',
    'deactivate_account.reason_other',
  ];

  @override
  void dispose() {
    _customReasonController.dispose();
    super.dispose();
  }

  Future<void> _deactivateAccount() async {
    // Validate selection
    if (_selectedReason == null) {
      MessageHandler.showMessage(context, 'deactivate_account.please_select_reason');
      return;
    }

    // If "Other" is selected, validate custom input
    if (_selectedReason == 'deactivate_account.reason_other') {
      if (_customReasonController.text.trim().isEmpty) {
        MessageHandler.showMessage(context, 'deactivate_account.please_enter_custom_reason');
        return;
      }
    }

    // Show confirmation dialog
    final confirmed = await _showConfirmationDialog();
    if (!confirmed) return;

    setState(() => _isDeactivating = true);

    try {
      // Prepare the reason to send
      String reasonToSend;
      if (_selectedReason == 'deactivate_account.reason_other') {
        reasonToSend = _customReasonController.text.trim();
      } else {
        reasonToSend = _selectedReason!.tr();
      }

      // Call your repository method to deactivate (not delete) the account
      final authRepo = ref.read(authRepositoryProvider);
      
      // You'll need to create this method in your repository
      final result = await authRepo.deactivateAccount(reason: reasonToSend);

      if (result['success'] == true) {
        if (mounted) {
          // Show success message explaining the 15-day period
          MessageHandler.showMessage(context, 'deactivate_account.success_message');
          
          // Wait a moment for the message to show
          await Future.delayed(const Duration(milliseconds: 500));
          
          // Call the callback to logout
          widget.onAccountDeactivated();
        }
      } else {
        if (mounted) {
          final errorKey = result['error_key'] ?? 'error.unknown';
          MessageHandler.showMessage(context, errorKey);
        }
      }
    } catch (e) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.unknown');
      }
    } finally {
      if (mounted) {
        setState(() => _isDeactivating = false);
      }
    }
  }

  Future<bool> _showConfirmationDialog() async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.pause_circle_outline, color: Colors.orange, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                tr('deactivate_account.confirm_title'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('deactivate_account.confirm_message'),
              style: const TextStyle(fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.withOpacity(0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('deactivate_account.grace_period_title'),
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.blue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('deactivate_account.grace_period_message'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blue.shade700,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              tr('common.cancel'),
              style: const TextStyle(color: greyText),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(tr('deactivate_account.yes_deactivate')),
          ),
        ],
      ),
    ) ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: white,
      appBar: AppBar(
        title: Text(
          tr('deactivate_account.title'),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: black,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: black),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
     
            // What Happens Section
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: greyBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('deactivate_account.what_happens_title'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: black,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildInfoRow(Icons.visibility_off, tr('deactivate_account.profile_hidden')),
                  _buildInfoRow(Icons.notifications_off, tr('deactivate_account.no_notifications')),
                  _buildInfoRow(Icons.restore, tr('deactivate_account.can_restore')),
                  _buildInfoRow(Icons.delete_forever, tr('deactivate_account.permanent_after_15')),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Section Title
            Text(
              tr('deactivate_account.reason_title'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: black,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              tr('deactivate_account.reason_subtitle'),
              style: const TextStyle(
                fontSize: 14,
                color: greyText,
                height: 1.4,
              ),
            ),

            const SizedBox(height: 20),

            // Reasons List
            ..._predefinedReasons.map((reason) {
              final isSelected = _selectedReason == reason;
              final isOther = reason == 'deactivate_account.reason_other';

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedReason = reason;
                        _showCustomInput = isOther;
                        if (!isOther) {
                          _customReasonController.clear();
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isSelected ? primaryYellow.withOpacity(0.1) : greyBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected ? primaryYellow : lightGrey,
                          width: 2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            color: isSelected ? primaryYellow : greyText,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              reason.tr(),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                color: isSelected ? black : greyText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),

            // Custom Reason Input
            if (_showCustomInput) ...[
              const SizedBox(height: 16),
              TextField(
                controller: _customReasonController,
                maxLines: 4,
                maxLength: 500,
                decoration: InputDecoration(
                  hintText: tr('deactivate_account.custom_reason_hint'),
                  hintStyle: TextStyle(color: greyText),
                  filled: true,
                  fillColor: greyBg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: lightGrey),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: primaryYellow, width: 2),
                  ),
                  counterStyle: TextStyle(color: greyText, fontSize: 12),
                ),
              ),
            ],

            const SizedBox(height: 32),

            // Deactivate Button
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _isDeactivating ? null : _deactivateAccount,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: white,
                  disabledBackgroundColor: lightGrey,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: _isDeactivating
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(white),
                        ),
                      )
                    : Text(
                        tr('deactivate_account.deactivate_button'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),

            const SizedBox(height: 16),

            // Cancel Button
            SizedBox(
              width: double.infinity,
              height: 54,
              child: OutlinedButton(
                onPressed: _isDeactivating ? null : () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: lightGrey, width: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  tr('common.cancel'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: greyText,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: greyText),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                color: greyText,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}