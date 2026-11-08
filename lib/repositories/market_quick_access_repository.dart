import 'dart:io';

import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';

class MarketQuickAccessItem {
  const MarketQuickAccessItem({
    required this.id,
    required this.hubName,
    required this.title,
    this.storeId,
    this.imageUrl,
    this.displayOrder = 0,
  });

  final int id;
  final int? storeId;
  final String hubName;
  final String title;
  final String? imageUrl;
  final int displayOrder;

  factory MarketQuickAccessItem.fromJson(Map<String, dynamic> json) {
    final hub = (json['hub_name'] ?? json['hubName'] ?? '').toString().trim();
    final title = (json['title'] ?? hub).toString().trim();
    final image = json['image_url'] ?? json['imageUrl'] ?? json['image'];
    final storeRaw = json['store_id'] ?? json['storeId'];
    return MarketQuickAccessItem(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      storeId: int.tryParse(storeRaw?.toString() ?? ''),
      hubName: hub,
      title: title.isEmpty ? hub : title,
      imageUrl: image?.toString(),
      displayOrder: int.tryParse(json['display_order']?.toString() ?? '') ?? 0,
    );
  }
}

class MarketQuickAccessRepository {
  Future<Map<String, dynamic>> fetchQuickAccess() async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get('/market-quick-access');
      final body = res.data;
      List<dynamic> raw = const [];
      if (body is Map && body['data'] is List) {
        raw = body['data'] as List;
      } else if (body is List) {
        raw = body;
      }
      final items = raw
          .whereType<Map>()
          .map((e) => MarketQuickAccessItem.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.hubName.isNotEmpty)
          .take(4)
          .toList();
      return {'success': true, 'data': items};
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }
}
