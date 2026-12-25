import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/router/app_router.dart';
import 'package:food_app/services/session_revoked_service.dart';

/// Clears the dead saved session, then opens login. Shown for a moment only.
class SessionRevokedGate extends ConsumerStatefulWidget {
  const SessionRevokedGate({super.key});

  @override
  ConsumerState<SessionRevokedGate> createState() => _SessionRevokedGateState();
}

class _SessionRevokedGateState extends ConsumerState<SessionRevokedGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _signOut());
  }

  Future<void> _signOut() async {
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {}
    ref.read(authStateProvider.notifier).state = false;
    SessionRevokedService.markDone();
    if (!mounted) return;
    AppRouter.goHome(const LoginPage());
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
