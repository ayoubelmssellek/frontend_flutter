import 'package:flutter/widgets.dart';
import 'package:food_app/pages/auth/account_banned_page.dart';
import 'package:food_app/router/app_router.dart';

/// A dashboard ban sets `users.status` to `banned`. The app must leave home
/// and show the banned screen as soon as that status is seen.
class AccountBanService {
  AccountBanService._();

  static const errorKey = 'auth.account_banned';

  static bool _visible = false;

  static bool isBannedStatus(dynamic status) {
    return status?.toString().toLowerCase() == 'banned';
  }

  static bool isBannedResponse(dynamic data) {
    if (data is! Map) return false;
    if (data['error_key']?.toString() == errorKey) return true;
    if (isBannedStatus(data['status'])) return true;
    final nested = data['data'];
    if (nested is Map && isBannedStatus(nested['status'])) return true;
    final user = data['user'];
    if (user is Map && isBannedStatus(user['status'])) return true;
    final me = data['me'];
    if (me is Map && isBannedStatus(me['status'])) return true;
    return false;
  }

  static void show() {
    if (_visible) return;
    _visible = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        AppRouter.goHome(const AccountBannedPage());
      } catch (_) {
        _visible = false;
      }
    });
  }

  static void markHidden() {
    _visible = false;
  }
}
