import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/legal/age_restricted_info_page.dart';
import 'package:food_app/providers/age_verification_provider.dart';
import 'package:food_app/services/age_verification_store.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/system_inset.dart';

String _ageTr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

/// Returns true when the user already confirmed, or confirms in this sheet.
Future<bool> ensureAgeVerified(
  BuildContext context, {
  WidgetRef? ref,
  int minAge = 18,
}) async {
  if (await AgeVerificationStore.isVerified()) {
    ref?.read(ageVerifiedProvider.notifier).state = true;
    return true;
  }
  if (!context.mounted) return false;

  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AgeConfirmSheet(minAge: minAge),
  );

  if (confirmed == true) {
    await AgeVerificationStore.markVerified();
    ref?.read(ageVerifiedProvider.notifier).state = true;
    return true;
  }
  return false;
}

bool parseRequiresAgeVerification(dynamic raw) {
  if (raw is bool) return raw;
  final s = raw?.toString().toLowerCase();
  return s == '1' || s == 'true';
}

class _AgeConfirmSheet extends StatefulWidget {
  const _AgeConfirmSheet({required this.minAge});

  final int minAge;

  @override
  State<_AgeConfirmSheet> createState() => _AgeConfirmSheetState();
}

class _AgeConfirmSheetState extends State<_AgeConfirmSheet> {
  bool _accepted = false;

  @override
  Widget build(BuildContext context) {
    final bottom = systemNavInset(context);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.hairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            _ageTr('age_gate.confirm_title', 'Confirm legal age'),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  _ageTr(
                    'age_gate.confirm_body',
                    'I confirm I am of legal age and I accept the terms and conditions of tobacco products.',
                  ),
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.4,
                    color: AppColors.body,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Checkbox(
                value: _accepted,
                activeColor: AppColors.primary,
                side: const BorderSide(color: AppColors.borderStrong),
                onChanged: (v) => setState(() => _accepted = v ?? false),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () {
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        AgeRestrictedInfoPage(minAge: widget.minAge),
                  ),
                );
              },
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                _ageTr('age_gate.learn_more', 'Learn more'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline,
                  decorationColor: AppColors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _accepted
                  ? () => Navigator.of(context).pop(true)
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                disabledBackgroundColor: AppColors.surfaceStrong,
                disabledForegroundColor: AppColors.muted,
                foregroundColor: AppColors.onPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                _ageTr('age_gate.confirm_button', 'Confirm'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 50,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: TextButton.styleFrom(
                backgroundColor: AppColors.surfaceStrong,
                foregroundColor: AppColors.ink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                _ageTr('age_gate.cancel', 'Cancel'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
