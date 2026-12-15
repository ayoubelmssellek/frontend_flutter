import 'package:flutter/material.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/home_page/client_floating_nav_bar.dart';

/// Shared list shell for Available Orders (refresh + scroll).
class AvailableOrdersListShell extends StatelessWidget {
  const AvailableOrdersListShell({
    super.key,
    required this.controller,
    required this.onRefresh,
    required this.itemCount,
    required this.itemBuilder,
  });

  final ScrollController controller;
  final Future<void> Function() onRefresh;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (scrollNotification) {
        return false;
      },
      child: RefreshIndicator(
        onRefresh: onRefresh,
        color: AppColors.primary,
        backgroundColor: Colors.white,
        child: ListView.builder(
          controller: controller,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + ClientFloatingNavBar.contentClearance,
          ),
          itemCount: itemCount,
          itemBuilder: itemBuilder,
        ),
      ),
    );
  }
}
