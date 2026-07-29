import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/favorites_provider.dart';
import 'package:food_app/theme/app_colors.dart';

String _favTr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

/// Small heart control for store / product favorite toggle.
class FavoriteHeartButton extends ConsumerWidget {
  const FavoriteHeartButton({
    super.key,
    required this.type,
    required this.id,
    this.storeId,
    this.title,
    this.subtitle,
    this.image,
    this.size = 22,
    this.color = Colors.white,
    this.backgroundColor,
    this.requireLogin = true,
  });

  final String type; // store | product
  final int id;
  final int? storeId;
  final String? title;
  final String? subtitle;
  final String? image;
  final double size;
  final Color color;
  final Color? backgroundColor;
  final bool requireLogin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loggedIn = ref.watch(authStateProvider);
    final favorites = ref.watch(favoritesProvider);
    final active = type == 'store'
        ? favorites.any((e) => e.isStore && e.favoritableId == id)
        : favorites.any((e) => e.isProduct && e.favoritableId == id);

    Future<void> onTap() async {
      if (!loggedIn) {
        if (!requireLogin) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _favTr('favorites.sign_in', 'Sign in to save favorites'),
            ),
          ),
        );
        return;
      }
      final notifier = ref.read(favoritesProvider.notifier);
      if (type == 'store') {
        await notifier.toggleStore(
          storeId: id,
          title: title,
          subtitle: subtitle,
          image: image,
        );
      } else {
        await notifier.toggleProduct(
          productId: id,
          storeId: storeId ?? 0,
          title: title,
          subtitle: subtitle,
          image: image,
        );
      }
    }

    final icon = Icon(
      active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      size: size,
      color: active ? AppColors.primary : color,
    );

    final tooltip = active
        ? _favTr('favorites.remove', 'Remove favorite')
        : _favTr('favorites.add', 'Add favorite');

    if (backgroundColor == null) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints.tightFor(width: size + 18, height: size + 18),
        icon: icon,
      );
    }

    return Material(
      color: backgroundColor,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size + 18,
          height: size + 18,
          child: Center(child: icon),
        ),
      ),
    );
  }
}
