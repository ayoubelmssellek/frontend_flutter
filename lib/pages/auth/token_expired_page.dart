// ignore_for_file: empty_catches

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/config/role_home_router.dart';
import 'package:food_app/core/token_refresh_service.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/theme/app_colors.dart';

/// Silent session keep-alive. Never logs the user out / never shows "session expired".
/// Refreshes the JWT and returns to the correct role home as if nothing happened.
class TokenExpiredPage extends ConsumerStatefulWidget {
  final String message;
  final bool allowGuestMode;

  const TokenExpiredPage({
    super.key,
    required this.message,
    this.allowGuestMode = true,
  });

  @override
  ConsumerState<TokenExpiredPage> createState() => _TokenExpiredPageState();
}

class _TokenExpiredPageState extends ConsumerState<TokenExpiredPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recover());
  }

  Future<void> _recover() async {
    // Retry a few times — network blips should not kick the user out.
    for (var i = 0; i < 3; i++) {
      try {
        final recovered =
            await TokenRefreshService.ensureFreshToken(force: true);
        if (recovered != null && recovered.isNotEmpty) {
          break;
        }
      } catch (_) {}
      await Future<void>.delayed(Duration(milliseconds: 400 * (i + 1)));
    }

    if (!mounted) return;
    // Keep logged-in flag; do not delete the token.
    ref.read(authStateProvider.notifier).state = true;
    final home = await RoleHomeRouter.homeFromSecureStorage();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => home),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: greyBg,
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
