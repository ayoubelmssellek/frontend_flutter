import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/repositories/promotional_banners_repository/promotional_banners_repository.dart';

/// Repository Provider
final promotionalBannersRepositoryProvider = Provider((ref) => PromotionalBannersRepository());

/// Get Promotional Banners Provider with language support
final promotionalBannersProvider = FutureProvider.family<Map<String, dynamic>, String?>((ref, languageCode) async {
  ref.keepAlive(); // ✅ Stays in memory when navigating away - no refetch on return!
  
  final bannersRepo = ref.read(promotionalBannersRepositoryProvider);
  return await bannersRepo.getPromotionalBanners(languageCode: languageCode);
});

/// Function to manually refresh promotional banners
void refreshPromotionalBanners(WidgetRef ref, {String? languageCode}) {
  ref.invalidate(promotionalBannersProvider(languageCode));
}