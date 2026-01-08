// ============================================
// 2. UPDATE CHECK PROVIDER
// ============================================
// File: providers/update_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/services/update_check_service.dart';

// Update Check Service Provider
final updateCheckServiceProvider = Provider<UpdateCheckService>((ref) {
  return UpdateCheckService();
});

// Update Check Provider
final updateCheckProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final service = ref.read(updateCheckServiceProvider);
  return await service.checkForUpdate();
});
