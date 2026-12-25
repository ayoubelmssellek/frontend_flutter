import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/pages/home/profile_page/contact_support_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/router/app_router.dart';
import 'package:food_app/services/account_ban_service.dart';
import 'package:food_app/theme/app_colors.dart';

class AccountBannedPage extends ConsumerStatefulWidget {
  const AccountBannedPage({super.key});

  @override
  ConsumerState<AccountBannedPage> createState() => _AccountBannedPageState();
}

class _AccountBannedPageState extends ConsumerState<AccountBannedPage> {
  bool _loggingOut = false;

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {}
    ref.read(authStateProvider.notifier).state = false;
    AccountBanService.markHidden();
    if (!mounted) return;
    AppRouter.goHome(const ClientHomePage());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F0E6),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.block, size: 44, color: Colors.red.shade700),
              ),
              const SizedBox(height: 24),
              Text(
                'not_approved_page.status_title_banned'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'not_approved_page.status_desc_banned'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  color: Colors.grey.shade800,
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () => ContactSupportPage.open(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text('not_approved_page.contact_support'.tr()),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton(
                  onPressed: _loggingOut ? null : _logout,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _loggingOut
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text('auth.logout'.tr()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
