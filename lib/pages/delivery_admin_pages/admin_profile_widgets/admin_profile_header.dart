import 'package:flutter/material.dart';
import 'package:food_app/core/image_helper.dart';

class AdminProfileHeader extends StatelessWidget {
  final Map<String, dynamic> userData;

  const AdminProfileHeader({super.key, required this.userData});

  String _getDefaultAvatar(String name) {
    final encodedName = Uri.encodeComponent(name);
    return 'https://ui-avatars.com/api/?name=$encodedName&background=2196F3&color=fff&size=200';
  }

  @override
  Widget build(BuildContext context) {
    final user = userData['data'] ?? {};
    
    final userName = user['name'] ?? 'Admin';
    final roleName = user['role_name'] ?? 'admin';
    
    // ✅ FIXED: Get avatar from delivery_driver data in API response
    final deliveryDriver = user['delivery_driver'] ?? {};
    final avatarPath = deliveryDriver['avatar'];
    final avatarUrl = avatarPath != null
        ? ImageHelper.getImageUrl(avatarPath)
        : _getDefaultAvatar(userName);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.blue,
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
                          Icons.admin_panel_settings,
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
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
                  Text(
                    roleName.replaceAll('_', ' ').toUpperCase(),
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