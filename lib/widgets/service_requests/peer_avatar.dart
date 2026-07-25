import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/theme/app_colors.dart';

/// Circular peer photo with letter fallback (driver / client).
class PeerAvatar extends StatelessWidget {
  const PeerAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.radius = 24,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String name;
  final String? avatarUrl;
  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;

  String get _initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final url = ImageHelper.getImageUrl(avatarUrl);
    final bg = backgroundColor ?? AppColors.navy.withValues(alpha: 0.12);
    final fg = foregroundColor ?? AppColors.navy;
    final size = radius * 2;

    Widget letter() => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Text(
            _initial,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: radius * 0.75,
              color: fg,
            ),
          ),
        );

    if (!ImageHelper.isValidUrl(url)) return letter();

    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, __) => letter(),
        errorWidget: (_, __, ___) => letter(),
      ),
    );
  }
}
