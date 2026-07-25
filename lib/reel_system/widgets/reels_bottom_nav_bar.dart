import 'package:flutter/material.dart';
import 'package:food_app/theme/app_colors.dart';

class ReelsBottomNavBar extends StatelessWidget {
  const ReelsBottomNavBar({super.key, this.currentIndex = 0});

  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    const accent = AppColors.primary;

    final items = const [
      (Icons.play_circle_fill_rounded, 'Feed'),
      (Icons.explore_rounded, 'Discover'),
      (Icons.shopping_cart_checkout_rounded, 'Cart'),
      (Icons.local_activity_rounded, 'Activity'),
      (Icons.person_rounded, 'Profile'),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xD9000000), Color(0xFF000000)],
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (var i = 0; i < items.length; i++)
            _TabItem(
              icon: items[i].$1,
              label: items[i].$2,
              active: i == currentIndex,
              accent: accent,
            ),
        ],
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final iconSize = active ? 26.0 : 22.0;
    final color = active ? accent : Colors.white.withOpacity(0.4);

    return SizedBox(
      width: 62,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: active
                ? BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: accent.withOpacity(0.5),
                        blurRadius: 12,
                        spreadRadius: 0.5,
                      ),
                    ],
                  )
                : null,
            child: Icon(icon, size: iconSize, color: color),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          const SizedBox(height: 3),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: active ? 8 : 0,
            height: 3,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ],
      ),
    );
  }
}
