// lib/providers/feature_flags_provider.dart
//
// Riverpod providers for app-wide feature flags.
//
// Usage in any ConsumerWidget / ConsumerState:
//   final flags = ref.watch(featureFlagsProvider).valueOrNull
//                 ?? AppFeatureFlags.defaults();
//
//   if (flags.showTrackOrder) { ... }

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/app_feature_flags_model.dart';
import 'package:food_app/repositories/feature_flags_repository.dart';

// Repository provider
final featureFlagsRepositoryProvider = Provider<FeatureFlagsRepository>(
  (ref) => FeatureFlagsRepository(),
);

// Async flags provider — fetched once per app session.
// Use .valueOrNull ?? AppFeatureFlags.defaults() at the call site so
// buttons are always visible while loading (fail-open).
final featureFlagsProvider = FutureProvider<AppFeatureFlags>((ref) async {
  final repo = ref.read(featureFlagsRepositoryProvider);
  return repo.getFlags();
});
