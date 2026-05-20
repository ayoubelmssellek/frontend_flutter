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

class _TrackingStopListenerState extends ConsumerState<TrackingStopListener> {
  @override
  void initState() {
    super.initState();
    TrackingForegroundService.installStopHandler(_onStopFromNotification);
  }

  Future<void> _onStopFromNotification() async {
    await ref
        .read(trackingControllerProvider.notifier)
        .stopAllTrackingByUser(clearRemote: true);
    await DriverClientTrackingFlow.onStoppedFromNotification();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
