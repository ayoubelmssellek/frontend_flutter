import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/support_link.dart';
import 'package:food_app/repositories/support_links_repository.dart';

final supportLinksRepositoryProvider = Provider<SupportLinksRepository>(
  (ref) => SupportLinksRepository(),
);

final supportLinksProvider = FutureProvider<List<SupportLink>>((ref) async {
  final result =
      await ref.read(supportLinksRepositoryProvider).fetchLinks();
  if (result['success'] != true) {
    throw Exception(result['error_key']?.toString() ?? 'error.unknown');
  }
  return (result['data'] as List).whereType<SupportLink>().toList();
});
