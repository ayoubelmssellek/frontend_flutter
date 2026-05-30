import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/providers/tracking_provider.dart';
import 'package:food_app/services/delivery/driver_client_tracking_pause_state.dart';
import 'package:food_app/services/delivery/driver_live_tracking_preferences.dart';
import 'package:food_app/services/location/location_permission_handler.dart';
import 'package:food_app/services/tracking/tracking_foreground_service.dart';
import 'package:food_app/widgets/delivery/driver_client_tracking_snackbar.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';

/// Delivery actions show a reminder snackbar when client live tracking is off.
class DriverClientTrackingFlow {
  DriverClientTrackingFlow._();

  static BuildContext? _aliveContext(BuildContext context) {
    if (context.mounted) return context;
    final root = AppInitializationService.navigatorKey?.currentContext;
    if (root != null && root.mounted) return root;
    return null;
  }

  static BuildContext? _appContext() {
    final root = AppInitializationService.navigatorKey?.currentContext;
    if (root != null && root.mounted) return root;
    return null;
  }

  static int? _lastHandledOrderId;
  static DateTime? _lastHandledAt;
  static const Duration _actionDebounce = Duration(seconds: 4);

  static bool _isActivelySharing(WidgetRef? ref, int? orderId) {
    if (ref == null || orderId == null) return false;
    final tracker = ref.read(trackingControllerProvider.notifier);
    return tracker.isTrackingOrder(orderId) || tracker.hasActiveOrder(orderId);
  }

  static bool _shouldDebounce(int? orderId) {
    if (orderId == null) return false;
    final lastAt = _lastHandledAt;
    if (_lastHandledOrderId != orderId || lastAt == null) return false;
    return DateTime.now().difference(lastAt) < _actionDebounce;
  }

  static void _markHandled(int? orderId) {
    _lastHandledOrderId = orderId;
    _lastHandledAt = DateTime.now();
  }

  static Future<void> onDeliveryAction(
    BuildContext context, {
    WidgetRef? ref,
    int? orderId,
    int? driverId,
    bool bypassDebounce = false,
    bool ensureForegroundLocation = false,
  }) async {
    await _syncPendingNotificationStop(ref, orderId);

    final handler = LocationPermissionHandler();
    final pausedByUser = await DriverClientTrackingPauseState.isPausedByUser();
    if (pausedByUser) {
      await DriverClientTrackingReminder.showReminder(
        context,
        ref: ref,
        orderId: orderId,
        driverId: driverId,
        pausedByUser: true,
      );
      _markHandled(orderId);
      return;
    }

    if (_isActivelySharing(ref, orderId) ||
        (!bypassDebounce && _shouldDebounce(orderId))) {
      return;
    }
    _markHandled(orderId);

    if (ensureForegroundLocation) {
      final screen = _aliveContext(context);
      if (screen == null) return;
      final result = await handler.requestDriverTrackingLocationAccess(screen);
      if (result != LocationPermissionResult.granted) {
        return;
      }
    }

    final declined = await handler.hasDriverBackgroundDisclosureDeclined();
    final accepted = await handler.hasDriverBackgroundDisclosureAccepted();

    if (!accepted) {
      await DriverClientTrackingReminder.showReminder(
        context,
        ref: ref,
        orderId: orderId,
        driverId: driverId,
        pausedByUser: false,
      );
      return;
    }

    if (accepted && !declined) {
      await _startTrackingIfPossible(ref, orderId, driverId);
      return;
    }

    if (declined) return;
  }

  static Future<void> _syncPendingNotificationStop(
    WidgetRef? ref,
    int? orderId,
  ) async {
    var stopRequested =
        await TrackingForegroundService.consumeStopTrackingRequest();
    if (!stopRequested && ref != null && orderId != null) {
      final tracker = ref.read(trackingControllerProvider.notifier);
      if (tracker.isUsingCustomForegroundForOrder(orderId)) {
        stopRequested = !await TrackingForegroundService.isRunning();
      }
    }
    if (!stopRequested) return;

    await onStoppedFromNotification();
    if (ref != null) {
      await ref
          .read(trackingControllerProvider.notifier)
          .stopAllTrackingByUser(clearRemote: true);
    }
  }

  /// Run after UI transitions (e.g. accept-order dialog closed).
  static void onDeliveryActionAfterFrame(
    BuildContext context, {
    WidgetRef? ref,
    int? orderId,
    int? driverId,
  }) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final screen = _aliveContext(context);
      if (screen == null) return;
      onDeliveryAction(
        screen,
        ref: ref,
        orderId: orderId,
        driverId: driverId,
        ensureForegroundLocation: true,
      );
    });
  }

  /// Called when the driver taps "Stop tracking" on the notification.
  static Future<void> onStoppedFromNotification() async {
    await DriverClientTrackingPauseState.markPausedByUser();
    DriverClientTrackingReminder.clearDismissedForOrder();
  }

  /// Snackbar "Enable" — disclosure if needed, then start tracking.
  static Future<void> showDisclosureAndEnable(
    BuildContext context, {
    WidgetRef? ref,
    int? orderId,
    int? driverId,
  }) async {
    if (_aliveContext(context) == null) return;

    final handler = LocationPermissionHandler();
    if (await handler.hasDriverBackgroundDisclosureAccepted()) {
      await _startTrackingIfPossible(ref, orderId, driverId);
      return;
    }

    final screen = _appContext();
    if (screen == null) return;
    // ignore: use_build_context_synchronously
    final consented = await handler.ensureDriverBackgroundDisclosureAccepted(
      // ignore: use_build_context_synchronously
      screen,
    );

    if (consented) {
      await _startTrackingIfPossible(ref, orderId, driverId);
    }
  }

  static Future<void> _startTrackingIfPossible(
    WidgetRef? ref,
    int? orderId,
    int? driverId,
  ) async {
    if (ref == null || orderId == null || driverId == null) return;
    if (!await DriverLiveTrackingPreferences.canShareWithClient()) return;

    final started = await ref
        .read(trackingControllerProvider.notifier)
        .switchActiveTrackingToOrder(
          orderId: orderId,
          driverId: driverId,
          clearRemoteForOthers: true,
        );
    if (started) {
      await DriverClientTrackingPauseState.clearPausedByUser();
      DriverClientTrackingReminder.hideIfVisible();
    }
  }
}
