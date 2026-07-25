import 'package:flutter/material.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_text_styles.dart';

/// Online/offline switch — same layout as before; track is white (not theme red).
class AppOnlineStatusToggle extends StatelessWidget {
  final bool isOnline;
  final bool isLoading;
  final ValueChanged<bool>? onChanged;
  final String? onlineLabel;
  final String? offlineLabel;
  final bool showLabel;

  const AppOnlineStatusToggle({
    super.key,
    required this.isOnline,
    this.isLoading = false,
    this.onChanged,
    this.onlineLabel,
    this.offlineLabel,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: black,
          ),
        ),
      );
    }

    final label = isOnline
        ? (onlineLabel ?? 'Online')
        : (offlineLabel ?? 'Offline');

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLabel) ...[
            Text(
              label,
              style: const TextStyle(fontSize: 14, color: black),
            ),
            const SizedBox(width: 8),
          ],
          // Override global red SwitchTheme — white track, green when on.
          Theme(
            data: Theme.of(context).copyWith(
              switchTheme: SwitchThemeData(
                thumbColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return Colors.green;
                  }
                  return AppColors.primary;
                }),
                trackColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return Colors.white;
                  }
                  return Colors.white.withOpacity(0.55);
                }),
                trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
              ),
            ),
            child: Switch(
              value: isOnline,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// Secondary tab strip under the yellow app bar (not a second app bar).
class AppSubTabBar extends StatelessWidget implements PreferredSizeWidget {
  final List<Tab> tabs;
  final TabController? controller;

  const AppSubTabBar({
    super.key,
    required this.tabs,
    this.controller,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kTextTabBarHeight);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.canvas,
      elevation: 0,
      child: TabBar(
        controller: controller,
        labelColor: AppColors.primary,
        unselectedLabelColor: AppColors.muted,
        indicatorColor: AppColors.primary,
        indicatorWeight: 2.5,
        labelStyle: AppTextStyles.cairo(
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: AppTextStyles.cairo(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        tabs: tabs,
      ),
    );
  }
}
