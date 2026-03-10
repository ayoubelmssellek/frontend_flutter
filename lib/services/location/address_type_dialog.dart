import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/saved_address_model.dart';

// Enhanced color palette
const Color primaryYellow = Color(0xFFCFC000);
const Color primaryYellowLight = Color(0xFFFBF7E0);
const Color secondaryRed = Color(0xFFC63232);
const Color secondaryRedLight = Color(0xFFFDF1F1);
const Color black = Color(0xFF1A1A1A);
const Color white = Color(0xFFFFFFFF);
const Color greyText = Color(0xFF757575);
const Color lightGrey = Color(0xFFF5F5F5);
const Color mediumGrey = Color(0xFFE0E0E0);
const Color darkGrey = Color(0xFF424242);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class AddressTypeDialog extends StatelessWidget {
  const AddressTypeDialog({super.key});

  static Future<AddressType?> show(BuildContext context) async {
    return await showModalBottomSheet<AddressType>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => const AddressTypeDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: mediumGrey,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              
              const SizedBox(height: 20),
              
              // Title with decorative element
              Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SizedBox(width: 40),
                        Expanded(
                          child: Text(
                            _tr('address_type.title', 'شنو هي هاذ البلاصة؟'),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: black,
                              letterSpacing: -0.2,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        // Close button with improved design
                        Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: lightGrey,
                          ),
                          child: IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close, size: 20),
                            color: darkGrey,
                            padding: const EdgeInsets.all(8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 32),
              
              // Address type options grid
              _buildOptionsGrid(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionsGrid(BuildContext context) {
    final options = [
      _TypeOptionData(
        icon: '🏠',
        label: _tr('address_type.home', 'المنزل'),
        type: AddressType.home,
        color: const Color(0xFFE6F0FA),
      ),
      _TypeOptionData(
        icon: '💼',
        label: _tr('address_type.work', 'العمل'),
        type: AddressType.work,
        color: const Color(0xFFE8F0E8),
      ),
      _TypeOptionData(
        icon: '🏋️',
        label: _tr('address_type.gym', 'قاعة الرياضة'),
        type: AddressType.gym,
        color: const Color(0xFFFCE4E4),
      ),
      _TypeOptionData(
        icon: '🏫',
        label: _tr('address_type.school', 'المدرسة'),
        type: AddressType.school,
        color: const Color(0xFFFEF6E0),
      ),
      _TypeOptionData(
        icon: '📍',
        label: _tr('address_type.other', 'أخرى'),
        type: AddressType.other,
        color: const Color(0xFFF0E6FA),
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.9,
      ),
      itemCount: options.length,
      itemBuilder: (context, index) {
        final option = options[index];
        return _buildTypeOption(
          context,
          icon: option.icon,
          label: option.label,
          type: option.type,
          backgroundColor: option.color,
        );
      },
    );
  }

  Widget _buildTypeOption(
    BuildContext context, {
    required String icon,
    required String label,
    required AddressType type,
    required Color backgroundColor,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pop(context, type),
        borderRadius: BorderRadius.circular(16),
        splashColor: backgroundColor.withOpacity(0.3),
        highlightColor: backgroundColor.withOpacity(0.1),
        child: Container(
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withOpacity(0.8)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Icon with glow effect
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    icon,
                    style: const TextStyle(fontSize: 28),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: black,
                    height: 1.2,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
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
  final String icon;
  final String label;
  final AddressType type;
  final Color color;

  _TypeOptionData({
    required this.icon,
    required this.label,
    required this.type,
    required this.color,
  });
}