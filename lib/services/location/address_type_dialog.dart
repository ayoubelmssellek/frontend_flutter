import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/theme/app_colors.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    if (translation == key || translation.startsWith('address_type.')) {
      return fallback;
    }
    return translation;
  } catch (_) {
    return fallback;
  }
}

class AddressTypeDialog extends StatelessWidget {
  const AddressTypeDialog({super.key});

  static Future<AddressType?> show(BuildContext context) async {
    return showModalBottomSheet<AddressType>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const AddressTypeDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.locale;
    final textDir =
        locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr;

    final options = <_TypeOptionData>[
      _TypeOptionData(
        icon: Icons.home_rounded,
        label: _tr('address_type.home', 'Home'),
        type: AddressType.home,
        tint: const Color(0xFFE8F0FA),
      ),
      _TypeOptionData(
        icon: Icons.work_rounded,
        label: _tr('address_type.work', 'Work'),
        type: AddressType.work,
        tint: const Color(0xFFE8F2E8),
      ),
      _TypeOptionData(
        icon: Icons.fitness_center_rounded,
        label: _tr('address_type.gym', 'Gym'),
        type: AddressType.gym,
        tint: const Color(0xFFFCEAEA),
      ),
      _TypeOptionData(
        icon: Icons.school_rounded,
        label: _tr('address_type.school', 'School'),
        type: AddressType.school,
        tint: const Color(0xFFF8F1DC),
      ),
      _TypeOptionData(
        icon: Icons.place_rounded,
        label: _tr('address_type.other', 'Other'),
        type: AddressType.other,
        tint: const Color(0xFFF0EAF6),
      ),
    ];

    return Directionality(
      textDirection: textDir,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: AppColors.scrim.withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, -8),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.hairline,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Material(
                      color: AppColors.surfaceStrong,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(context),
                        child: const SizedBox(
                          width: 36,
                          height: 36,
                          child: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: AppColors.body,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        _tr(
                          'address_type.title',
                          'What kind of place is this?',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 36),
                  ],
                ),
                const SizedBox(height: 18),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: options.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 0.92,
                  ),
                  itemBuilder: (context, index) {
                    final option = options[index];
                    return _TypeGridCard(
                      icon: option.icon,
                      label: option.label,
                      tint: option.tint,
                      onTap: () => Navigator.pop(context, option.type),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeGridCard extends StatelessWidget {
  const _TypeGridCard({
    required this.icon,
    required this.label,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: tint,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.scrim.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(icon, size: 24, color: AppColors.primary),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeOptionData {
  const _TypeOptionData({
    required this.icon,
    required this.label,
    required this.type,
    required this.tint,
  });

  final IconData icon;
  final String label;
  final AddressType type;
  final Color tint;
}
