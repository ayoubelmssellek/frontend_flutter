import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:food_app/theme/app_colors.dart';

class ClientNavDestination {
  const ClientNavDestination({
    required this.icon,
    required this.label,
    this.showDot = false,
  });

  final IconData icon;
  final String label;
  final bool showDot;
}

/// Floating glass pill. The page shows on the left, right, and bottom,
/// and through the blur.
class ClientFloatingNavBar extends StatelessWidget {
  const ClientFloatingNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<ClientNavDestination> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  static const double outerInset = 16;
  static const double bottomInset = 12;
  static const double innerPadH = 8;
  static const double innerPadV = 4;

  /// Space a scrolling page needs so its last row clears the glass.
  static const double contentClearance = 78;

  /// Screen-X of a tab center, after RTL mirroring of [indexFromLeft].
  static double tabCenterX({
    required double width,
    required int indexFromLeft,
    required int count,
  }) {
    final n = count <= 0 ? 1 : count;
    final inner = width - outerInset * 2 - innerPadH * 2;
    final tab = inner / n;
    return outerInset + innerPadH + tab * (indexFromLeft + 0.5);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(outerInset, 0, outerInset, bottomInset),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: AppColors.ink.withValues(alpha: 0.08),
              blurRadius: 1,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.78),
                    const Color(0xFFF3EFE6).withValues(alpha: 0.62),
                  ],
                ),
                border: Border.all(
                  color: AppColors.ink.withValues(alpha: 0.16),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: innerPadH,
                  vertical: innerPadV,
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: _NavSlot(
                          destination: items[i],
                          selected: i == currentIndex,
                          onTap: () => onTap(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavSlot extends StatelessWidget {
  const _NavSlot({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final ClientNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.ink.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            border: selected
                ? Border.all(color: AppColors.ink.withValues(alpha: 0.12))
                : null,
          ),
          child: SizedBox(
            width: 28,
            height: 28,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  destination.icon,
                  size: 24,
                  color: selected
                      ? AppColors.ink
                      : AppColors.ink.withValues(alpha: 0.48),
                ),
                if (destination.showDot)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.4),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
