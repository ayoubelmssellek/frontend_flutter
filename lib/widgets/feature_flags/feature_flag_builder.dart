import 'package:flutter/material.dart';
import 'package:food_app/services/feature_flags_service.dart';

/// Renders [child] only while [flagKey] is ON. Rebuilds when flags refresh (resume / /home).
class FeatureFlagBuilder extends StatelessWidget {
  const FeatureFlagBuilder({
    super.key,
    required this.flagKey,
    required this.child,
    this.fallback,
  });

  final String flagKey;
  final Widget child;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: FeatureFlagsService.instance,
      builder: (context, _) {
        if (FeatureFlagsService.instance.isOn(flagKey)) {
          return child;
        }
        return fallback ?? const SizedBox.shrink();
      },
    );
  }
}
