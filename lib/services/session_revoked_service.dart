import 'package:flutter/widgets.dart';
import 'package:food_app/pages/auth/session_revoked_gate.dart';
import 'package:food_app/router/app_router.dart';

/// The backend answers `auth.session_revoked` when a saved token is dead for good
/// (the account was banned and then restored, or deleted). Only this key signs the
/// user out. A plain expiry or a network error never does, so refresh stays infinite.
class SessionRevokedService {
  SessionRevokedService._();

  static const errorKey = 'auth.session_revoked';

  static bool _handling = false;

  static bool isRevokedResponse(dynamic data) {
    if (data is! Map) return false;
    return data['error_key']?.toString() == errorKey;
  }

  /// GET /home keeps the public catalog for a dead session and flags it here.
  static bool isRevokedHome(dynamic data) {
    if (data is! Map) return false;
    final nested = data['data'];
    return nested is Map && nested['session_revoked'] == true;
  }

  static void show() {
    if (_handling) return;
    _handling = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        AppRouter.goHome(const SessionRevokedGate());
      } catch (_) {
        _handling = false;
      }
    });
  }

  static void markDone() {
    _handling = false;
  }
}
