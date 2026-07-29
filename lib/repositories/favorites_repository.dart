import 'package:food_app/core/api_client.dart';
import 'package:food_app/services/favorites_local_store.dart';

class FavoritesRepository {
  Future<Map<String, dynamic>> list({String? type}) async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get(
        '/client/favorites',
        queryParameters: {
          if (type != null && type.isNotEmpty) 'type': type,
        },
      );
      if (res.statusCode != 200) {
        return {'success': false};
      }
      final body = res.data;
      if (body is! Map) return {'success': false};
      final raw = body['data'];
      final items = <FavoriteItem>[];
      if (raw is List) {
        for (final row in raw) {
          if (row is Map) {
            items.add(FavoriteItem.fromJson(Map<String, dynamic>.from(row)));
          }
        }
      }
      return {'success': true, 'items': items};
    } catch (_) {
      return {'success': false};
    }
  }

  Future<Map<String, dynamic>> toggle({
    required String type,
    required int id,
    int? businessOwnerId,
    String? title,
    String? subtitle,
    String? image,
  }) async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.post(
        '/client/favorites/toggle',
        data: {
          'type': type,
          'id': id,
          if (businessOwnerId != null) 'business_owner_id': businessOwnerId,
          if (title != null) 'title': title,
          if (subtitle != null) 'subtitle': subtitle,
          if (image != null) 'image': image,
        },
      );
      if (res.statusCode != 200) {
        return {'success': false};
      }
      final body = res.data;
      if (body is! Map) return {'success': false};
      FavoriteItem? item;
      if (body['data'] is Map) {
        item = FavoriteItem.fromJson(
          Map<String, dynamic>.from(body['data'] as Map),
        );
      }
      return {
        'success': body['success'] == true,
        'favorited': body['favorited'] == true,
        'item': item,
      };
    } catch (_) {
      return {'success': false};
    }
  }
}
