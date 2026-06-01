import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/providers/tracking_provider.dart';
import 'package:food_app/services/delivery/driver_client_tracking_flow.dart';
import 'package:food_app/services/tracking/tracking_foreground_service.dart';

/// Wires the Android notification "Stop tracking" action to [TrackingController].
class TrackingStopListener extends ConsumerStatefulWidget {
  const TrackingStopListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<TrackingStopListener> createState() =>
      _TrackingStopListenerState();
}

class _TrackingStopListenerState extends ConsumerState<TrackingStopListener>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    TrackingForegroundService.installStopHandler(_onStopFromNotification);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumePendingStopRequest();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    TrackingForegroundService.clearStopHandler(_onStopFromNotification);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _consumePendingStopRequest();
    }
  }

  Future<void> _onStopFromNotification({bool consumeRequest = true}) async {
    if (consumeRequest) {
      await TrackingForegroundService.consumeStopTrackingRequest();
    }
    if (!mounted) return;
    await DriverClientTrackingFlow.onStoppedFromNotification();
    if (!mounted) return;
    await ref
        .read(trackingControllerProvider.notifier)
        .stopAllTrackingByUser(clearRemote: true);
  }

  Future<void> _consumePendingStopRequest() async {
    final requested =
        await TrackingForegroundService.consumeStopTrackingRequest();
    if (!requested || !mounted) return;
    await _onStopFromNotification(consumeRequest: false);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
