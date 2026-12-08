import 'package:flutter/material.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:easy_localization/easy_localization.dart';

class DeliveryProfileHeader extends StatelessWidget {
  final Map<String, dynamic> userData;

  const DeliveryProfileHeader({super.key, required this.userData});

  String _roleLabel(String roleName) {
    const driverRoles = {
      'delivery',
      'delivery_driver',
      'delivery_man',
      'delivery_admin',
      'admin_delivery_driver',
      'driver_admin',
    };
    const fallback = 'delivery_profile_header.role_delivery_driver';
    final normalized = roleName.toLowerCase().trim();
    final key = driverRoles.contains(normalized)
        ? fallback
        : 'delivery_profile_header.role_$normalized';
    final text = key.tr();
    return text == key ? fallback.tr() : text;
  }

  String _getDefaultAvatar(String name) {
    final encodedName = Uri.encodeComponent(name);
    return 'https://ui-avatars.com/api/?name=$encodedName&background=FF5722&color=fff&size=200';
  }

  @override
  Widget build(BuildContext context) {
    final user = userData['data'] ?? {};
    final deliveryDriver = user['delivery_driver'] ?? {};

    final userName = user['name'] ?? 'delivery_profile_header.driver'.tr();
    final roleName = (user['role_name'] ?? 'delivery_driver').toString();

    final avatarPath = deliveryDriver['avatar'];
    final avatarUrl = avatarPath != null
        ? ImageHelper.getImageUrl(avatarPath)
        : _getDefaultAvatar(userName);

    final roleText = _roleLabel(roleName);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Avatar with smaller size
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.deepOrange,
                  width: 2,
                ),
              ),
              child: ClipOval(
                child: CustomNetworkImage(
                  imageUrl: avatarUrl,
                  width: 60,
                  height: 60,
                  fit: BoxFit.cover,
                  placeholder: 'avatar',
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      width: 60,
                      height: 60,
                      color: Colors.grey.shade200,
                      child: Center(
                        child: Icon(
                          Icons.person,
                          size: 30,
                          color: Colors.grey.shade400,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: 16),
            // User info in a more compact layout
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Name in one line
                  Text(
                    userName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  // Role with smaller text
                  Text(
                    roleText,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}