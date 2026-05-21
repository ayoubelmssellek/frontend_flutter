import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/services/delivery/driver_client_tracking_flow.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';

/// Reminds drivers after they declined live-tracking disclosure.
class DriverClientTrackingReminder {
  DriverClientTrackingReminder._();

  static const Color _gold = Color(0xFFCFC000);
  static const Color _red = Color(0xFFC63232);
  static const Color _surface = Color(0xFF1E1E1E);

  static void clearDismissedForOrder() {
    // Kept for existing callers; reminders are action-based and can reappear
    // on the next delivery action until tracking is enabled.
  }

  static void hideIfVisible() {
    final root = AppInitializationService.navigatorKey?.currentContext;
    if (root == null || !root.mounted) return;
    ScaffoldMessenger.maybeOf(root)?.hideCurrentSnackBar();
  }

  static String _tr(String key, String fallback) {
    try {
      final t = key.tr();
      return t == key ? fallback : t;
    } catch (_) {
      return fallback;
    }
  }

  /// Screen context — not the SnackBar overlay context.
  static BuildContext? _aliveContext(BuildContext hostContext) {
    if (hostContext.mounted) return hostContext;
    final root = AppInitializationService.navigatorKey?.currentContext;
    if (root != null && root.mounted) return root;
    return null;
  }

  /// Customer is not seeing live location (declined disclosure or stopped sharing).
  static Future<void> showReminder(
    BuildContext hostContext, {
    WidgetRef? ref,
    int? orderId,
    int? driverId,
    bool pausedByUser = false,
  }) async {
    final screen = _aliveContext(hostContext);
    if (screen == null) return;

    final message = pausedByUser
        ? _tr(
            'driver_live_tracking.snackbar_message_paused',
            'You stopped live tracking — your customer can\'t follow you on the map. Tap Enable to share again.',
          )
        : _tr(
            'driver_live_tracking.snackbar_message',
            'Your customer can\'t follow you on the map — enable live tracking for a better delivery experience.',
          );

    final messenger = ScaffoldMessenger.maybeOf(screen);
    if (messenger == null) return;

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      _buildSnackBar(
        hostContext: screen,
        message: message,
        ref: ref,
        orderId: orderId,
        driverId: driverId,
      ),
    );
  }

  static Future<void> showReminderFromApp({
    WidgetRef? ref,
    int? orderId,
    int? driverId,
    bool pausedByUser = false,
  }) async {
    final root = AppInitializationService.navigatorKey?.currentContext;
    if (root == null || !root.mounted) return;
    await showReminder(
      root,
      ref: ref,
      orderId: orderId,
      driverId: driverId,
      pausedByUser: pausedByUser,
    );
  }

  static Future<void> showTrackingActive(BuildContext hostContext) async {
    final screen = _aliveContext(hostContext);
    if (screen == null) return;

    final messenger = ScaffoldMessenger.maybeOf(screen);
    if (messenger == null) return;

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1E1E1E),
        duration: const Duration(seconds: 5),
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Row(
          children: [
            const Icon(Icons.location_on_rounded, color: _gold, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _tr(
                  'driver_live_tracking.snackbar_active',
                  'Live tracking is active. Your customer can follow your delivery on the map.',
                ),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> showTrackingActiveFromApp() async {
    final root = AppInitializationService.navigatorKey?.currentContext;
    if (root == null || !root.mounted) return;
    await showTrackingActive(root);
  }

  static void _hideSnackBar(BuildContext hostContext) {
    final screen = _aliveContext(hostContext);
    if (screen == null) return;
    ScaffoldMessenger.maybeOf(screen)?.hideCurrentSnackBar();
  }

  static void _onEnablePressed({
    required BuildContext hostContext,
    WidgetRef? ref,
    int? orderId,
    int? driverId,
  }) {
    _hideSnackBar(hostContext);

    SchedulerBinding.instance.addPostFrameCallback((_) {
      final screen = _aliveContext(hostContext);
      if (screen == null) return;
      DriverClientTrackingFlow.showDisclosureAndEnable(
        screen,
        ref: ref,
        orderId: orderId,
        driverId: driverId,
      );
    });
  }

  static SnackBar _buildSnackBar({
    required BuildContext hostContext,
    required String message,
    WidgetRef? ref,
    int? orderId,
    int? driverId,
  }) {
    return SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      padding: EdgeInsets.zero,
      duration: const Duration(days: 1),
      dismissDirection: DismissDirection.none,
      content: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _gold.withValues(alpha: 0.5)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _red.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.location_off_rounded,
                    color: _gold,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      _hideSnackBar(hostContext);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      _tr('driver_live_tracking.snackbar_close', 'Close'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _onEnablePressed(
                      hostContext: hostContext,
                      ref: ref,
                      orderId: orderId,
                      driverId: driverId,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: _red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      _tr('driver_live_tracking.snackbar_action', 'Enable'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
