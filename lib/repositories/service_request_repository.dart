import 'dart:io';

import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/token_refresh_service.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/utils/whole_dirham.dart';

class ServiceRequestRepository {
  Future<Map<String, dynamic>> _wrap(Future<Response> Function() call) async {
    try {
      await ApiClient.setAuthHeader();
      final res = await call();
      final data = res.data;
      if (data is Map && data['success'] == false) {
        return {
          'success': false,
          'error_key': data['error_key'] ?? 'error.generic',
          'message': data['message']?.toString(),
          'data': data['data'],
        };
      }
      return {
        'success': true,
        'data': data is Map ? (data['data'] ?? data) : data,
        'message_key': data is Map ? data['message_key'] : null,
        'raw': data,
      };
    } on DioException catch (e) {
      final responseData = e.response?.data;
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
        'message': responseData is Map
            ? (responseData['message'] ?? responseData['error'])?.toString()
            : null,
        'data': responseData,
        'status_code': e.response?.statusCode,
      };
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  List<ServiceRequestModel> _listFrom(dynamic data) {
    if (data is! List) return [];
    final items = <ServiceRequestModel>[];
    for (final e in data) {
      if (e is! Map) continue;
      try {
        items.add(ServiceRequestModel.fromJson(Map<String, dynamic>.from(e)));
      } catch (_) {}
    }
    return items;
  }

  ServiceRequestModel? _oneFrom(dynamic data) {
    if (data is! Map) return null;
    try {
      return ServiceRequestModel.fromJson(Map<String, dynamic>.from(data));
    } catch (_) {
      return null;
    }
  }

  Future<List<ServiceRequestHandlingLabel>> handlingLabels({
    String? languageCode,
  }) async {
    final result = await _wrap(
      () => ApiClient.dio.get(
        '/service-request-handling-labels',
        options: languageCode == null
            ? null
            : Options(headers: {'Accept-Language': languageCode}),
      ),
    );
    if (result['success'] != true) return const [];
    final data = result['data'];
    if (data is! List) return const [];
    final labels = <ServiceRequestHandlingLabel>[];
    for (final row in data) {
      if (row is! Map) continue;
      final label = ServiceRequestHandlingLabel.fromJson(
        Map<String, dynamic>.from(row),
      );
      if (label.id > 0) labels.add(label);
    }
    return labels;
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> payload) async {
    final result = await _wrap(() => ApiClient.dio.post('/service-requests', data: payload));
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
    }
    return result;
  }

  /// Create-screen estimate: From→To delivery + service (no items). Not final price.
  Future<Map<String, dynamic>> tripFeePreview({
    required double pickupLatitude,
    required double pickupLongitude,
    required double latitude,
    required double longitude,
  }) async {
    await TokenRefreshService.ensureFreshToken();
    final result = await _wrap(
      () => ApiClient.dio.post(
        '/service-requests/trip-fee-preview',
        data: {
          'pickup_latitude': pickupLatitude,
          'pickup_longitude': pickupLongitude,
          'latitude': latitude,
          'longitude': longitude,
        },
      ),
    );
    if (result['success'] == true && result['data'] is Map) {
      final map = Map<String, dynamic>.from(result['data'] as Map);
      result['delivery_fee'] = _toDouble(map['delivery_fee']);
      result['service_fee'] = _toDouble(map['service_fee']);
      result['distance_km'] = _toDouble(map['distance_km']);
      result['estimate_only'] = map['estimate_only'] == true;
    }
    if (result['success'] == true && result['delivery_fee'] != null) {
      return result;
    }

    // Km preview failed → dashboard base + service, same as a normal-order fallback.
    final fallback = await _tripDashboardFallback();
    if (fallback != null) return fallback;
    return result;
  }

  /// Dashboard base + service for the create screen. Null when those rates are missing.
  Future<Map<String, dynamic>?> _tripDashboardFallback() async {
    try {
      final feesRes = await _wrap(() => ApiClient.dio.get('/delivery-fees'));
      if (feesRes['success'] != true) return null;
      dynamic data = feesRes['data'];
      if (data is Map && data['data'] is Map) data = data['data'];
      if (data is! Map) return null;
      final delivery = _toDouble(data['base_delivery_fee']);
      final service = _toDouble(data['service_fee']);
      if (delivery == null || service == null) return null;
      return {
        'success': true,
        'delivery_fee': wholeDirham(delivery).toDouble(),
        'service_fee': wholeDirham(service).toDouble(),
        'distance_km': 0,
        'fee_source': 'dashboard_fallback',
      };
    } catch (_) {
      return null;
    }
  }

  double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  /// Upload a local image for create-request or chat. Returns storage `path`.
  Future<Map<String, dynamic>> uploadPhoto(File file) async {
    final result = await _wrap(
      () async {
        final form = FormData.fromMap({
          'photo': await MultipartFile.fromFile(
            file.path,
            filename: file.path.split(RegExp(r'[\\/]')).last,
          ),
        });
        return ApiClient.dio.post(
          '/service-requests/photos',
          data: form,
          options: Options(headers: {'Content-Type': 'multipart/form-data'}),
        );
      },
    );
    if (result['success'] == true && result['data'] is Map) {
      final map = Map<String, dynamic>.from(result['data'] as Map);
      result['path'] = map['path']?.toString();
      result['url'] = map['url']?.toString();
    }
    return result;
  }

  Future<Map<String, dynamic>> clientList() async {
    final result = await _wrap(() => ApiClient.dio.get('/client/service-requests'));
    if (result['success'] == true) {
      result['requests'] = _listFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> clientActive() async {
    final result = await _wrap(() => ApiClient.dio.get('/client/service-requests/active'));
    if (result['success'] == true) {
      result['requests'] = _listFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> clientHistory({
    int page = 1,
    int perPage = 10,
  }) async {
    final result = await _wrap(
      () => ApiClient.dio.get(
        '/client/service-requests/history',
        queryParameters: {'page': page, 'per_page': perPage},
      ),
    );
    if (result['success'] == true) {
      final requests = _listFrom(result['data']);
      result['requests'] = requests;
      result['has_more'] = _hasMoreFrom(result['raw'], requests.length, perPage);
      result['page'] = page;
    }
    return result;
  }

  Future<Map<String, dynamic>> openForDrivers({
    double? latitude,
    double? longitude,
    double radiusKm = 25,
  }) async {
    final result = await _wrap(
      () => ApiClient.dio.get(
        '/delivery-driver/service-requests/open',
        queryParameters: {
          if (latitude != null) 'latitude': latitude,
          if (longitude != null) 'longitude': longitude,
          'radius_km': radiusKm,
        },
      ),
    );
    if (result['success'] == true) {
      result['requests'] = _listFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> driverMine() async {
    final result =
        await _wrap(() => ApiClient.dio.get('/delivery-driver/service-requests/mine'));
    if (result['success'] == true) {
      result['requests'] = _listFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> driverHistory({
    int page = 1,
    int perPage = 10,
  }) async {
    final result = await _wrap(
      () => ApiClient.dio.get(
        '/delivery-driver/service-requests/history',
        queryParameters: {'page': page, 'per_page': perPage},
      ),
    );
    if (result['success'] == true) {
      final requests = _listFrom(result['data']);
      result['requests'] = requests;
      result['has_more'] = _hasMoreFrom(result['raw'], requests.length, perPage);
      result['page'] = page;
    }
    return result;
  }

  bool _hasMoreFrom(dynamic raw, int fetchedCount, int perPage) {
    if (raw is Map) {
      final meta = raw['meta'];
      if (meta is Map) {
        return meta['has_more'] == true;
      }
    }
    return fetchedCount >= perPage;
  }

  Future<Map<String, dynamic>> show(int id) async {
    final result = await _wrap(() => ApiClient.dio.get('/service-requests/$id'));
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> claim(int id) async {
    final result = await _wrap(
      () => ApiClient.dio.post('/delivery-driver/service-requests/$id/claim'),
    );
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> createQuote(
    int id, {
    double itemsAmount = 0,
    double? offeredPrice,
    bool acceptClientPrice = false,
    String? message,
    double? driverLatitude,
    double? driverLongitude,
    bool asDriver = true,
  }) async {
    final path = asDriver
        ? '/delivery-driver/service-requests/$id/quotes'
        : '/client/service-requests/$id/quotes';
    final fareBid = offeredPrice != null || acceptClientPrice;
    final result = await _wrap(
      () => ApiClient.dio.post(
        path,
        data: {
          if (!fareBid) 'items_amount': itemsAmount,
          if (offeredPrice != null) 'offered_price': offeredPrice,
          if (acceptClientPrice) 'accept_client_price': true,
          if (message != null && message.isNotEmpty) 'message': message,
          if (asDriver && driverLatitude != null)
            'driver_latitude': driverLatitude,
          if (asDriver && driverLongitude != null)
            'driver_longitude': driverLongitude,
        },
      ),
    );
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
      final raw = result['raw'];
      if (raw is Map && raw['fee_breakdown'] is Map) {
        result['fee_breakdown'] =
            Map<String, dynamic>.from(raw['fee_breakdown'] as Map);
      }
    }
    return result;
  }

  /// Live total preview for the offer sheet (does not create a quote).
  /// Falls back to dashboard base + service fees if km preview fails.
  Future<Map<String, dynamic>?> previewQuote(
    int id, {
    required double itemsAmount,
    double? driverLatitude,
    double? driverLongitude,
    bool asDriver = true,
  }) async {
    final path = asDriver
        ? '/delivery-driver/service-requests/$id/quotes/preview'
        : '/client/service-requests/$id/quotes/preview';
    final result = await _wrap(
      () => ApiClient.dio.post(
        path,
        data: {
          'items_amount': itemsAmount,
          if (asDriver && driverLatitude != null)
            'driver_latitude': driverLatitude,
          if (asDriver && driverLongitude != null)
            'driver_longitude': driverLongitude,
        },
      ),
    );
    if (result['success'] == true) {
      final raw = result['raw'];
      if (raw is Map && raw['fee_breakdown'] is Map) {
        return Map<String, dynamic>.from(raw['fee_breakdown'] as Map);
      }
      if (result['fee_breakdown'] is Map) {
        return Map<String, dynamic>.from(result['fee_breakdown'] as Map);
      }
    }

    // Preview/km failed → dashboard base + service from the server row.
    return _dashboardFeeFallback(itemsAmount);
  }

  Future<Map<String, dynamic>?> _dashboardFeeFallback(double itemsAmount) async {
    try {
      final feesRes = await _wrap(() => ApiClient.dio.get('/delivery-fees'));
      if (feesRes['success'] != true) return null;
      dynamic data = feesRes['data'];
      if (data is Map && data['data'] is Map) data = data['data'];
      if (data is! Map) return null;
      final delivery = _toDouble(data['base_delivery_fee']);
      final service = _toDouble(data['service_fee']);
      if (delivery == null || service == null) return null;

      final items = wholeDirham(itemsAmount).toDouble();
      final deliveryWhole = wholeDirham(delivery).toDouble();
      final serviceWhole = wholeDirham(service).toDouble();
      final total = (items + deliveryWhole + serviceWhole).toDouble();
      return {
        'items_amount': items,
        'delivery_fee': deliveryWhole,
        'service_fee': serviceWhole,
        'total': total,
        'distance_km': 0,
        'fee_source': 'dashboard_fallback',
      };
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> listQuotes(int id) async {
    final result = await _wrap(
      () => ApiClient.dio.get('/client/service-requests/$id/quotes'),
    );
    if (result['success'] == true) {
      final data = result['data'];
      if (data is Map) {
        final reqMap = data['request'];
        if (reqMap is Map) {
          result['request'] = _oneFrom(Map<String, dynamic>.from(reqMap));
        }
        final quotesRaw = data['quotes'];
        if (quotesRaw is List) {
          result['quotes'] = quotesRaw
              .whereType<Object>()
              .map((row) {
                if (row is Map<String, dynamic>) {
                  return ServiceRequestQuote.fromJson(row);
                }
                if (row is Map) {
                  return ServiceRequestQuote.fromJson(
                    Map<String, dynamic>.from(row),
                  );
                }
                return null;
              })
              .whereType<ServiceRequestQuote>()
              .toList();
        }
      }
    }
    return result;
  }

  Future<Map<String, dynamic>> acceptQuote(
    int id, {
    bool asDriver = false,
    int? quoteId,
  }) async {
    final path = asDriver
        ? '/delivery-driver/service-requests/$id/quotes/accept'
        : (quoteId != null
            ? '/client/service-requests/$id/quotes/$quoteId/accept'
            : '/client/service-requests/$id/quotes/accept');
    final result = await _wrap(
      () => ApiClient.dio.post(
        path,
        data: quoteId != null && asDriver ? {'quote_id': quoteId} : null,
      ),
    );
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> denyQuote(
    int id, {
    bool asDriver = false,
    int? quoteId,
  }) async {
    final path = asDriver
        ? '/delivery-driver/service-requests/$id/quotes/deny'
        : (quoteId != null
            ? '/client/service-requests/$id/quotes/$quoteId/deny'
            : '/client/service-requests/$id/quotes/deny');
    final result = await _wrap(
      () => ApiClient.dio.post(
        path,
        data: quoteId != null && asDriver ? {'quote_id': quoteId} : null,
      ),
    );
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> markDelivered(int id) async {
    final result = await _wrap(
      () => ApiClient.dio.post('/delivery-driver/service-requests/$id/deliver'),
    );
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> confirmComplete(int id) async {
    final result = await _wrap(
      () => ApiClient.dio.post('/client/service-requests/$id/complete'),
    );
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> reportNotReceived(
    int id, {
    String? message,
  }) async {
    final result = await _wrap(
      () => ApiClient.dio.post(
        '/client/service-requests/$id/report-not-received',
        data: {
          if (message != null && message.isNotEmpty) 'message': message,
        },
      ),
    );
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> cancel(int id, {String? reason}) async {
    final result = await _wrap(
      () => ApiClient.dio.post(
        '/service-requests/$id/cancel',
        data: {if (reason != null) 'reason': reason},
      ),
    );
    if (result['success'] == true) {
      result['request'] = _oneFrom(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> getMessages(int id, {int afterId = 0}) async {
    final result = await _wrap(
      () => ApiClient.dio.get(
        '/service-requests/$id/messages',
        queryParameters: {if (afterId > 0) 'after_id': afterId},
      ),
    );
    if (result['success'] == true && result['data'] is Map) {
      final map = Map<String, dynamic>.from(result['data'] as Map);
      final list = map['messages'];
      final messages = <ServiceRequestMessage>[];
      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            messages.add(
              ServiceRequestMessage.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
      result['messages'] = messages;
      result['chat_room_id'] = map['chat_room_id']?.toString();
    }
    return result;
  }

  Future<Map<String, dynamic>> sendMessage(
    int id,
    String body, {
    String? clientMsgId,
    String type = 'text',
    String caption = '',
  }) async {
    final note = caption.trim();
    Future<Map<String, dynamic>> post({required bool includeClientId}) {
      return _wrap(
        () => ApiClient.dio.post(
          '/service-requests/$id/messages',
          data: {
            'body': body,
            'type': type,
            if (note.isNotEmpty) 'caption': note,
            if (includeClientId &&
                clientMsgId != null &&
                clientMsgId.isNotEmpty)
              'client_msg_id': clientMsgId,
          },
        ),
      );
    }

    var result = await post(includeClientId: true);

    // Older servers may reject unknown client_msg_id validation — retry plain.
    if (result['success'] != true && result['status_code'] == 422) {
      result = await post(includeClientId: false);
    }

    if (result['success'] == true) {
      final parsed = _parseSentMessage(result['data']) ??
          _parseSentMessage(result['raw']);
      if (parsed != null) {
        result['message'] = parsed;
      }
    }
    return result;
  }

  ServiceRequestMessage? _parseSentMessage(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    // Shape A: message object itself
    if (map.containsKey('id') &&
        (map.containsKey('body') || map.containsKey('sender_role'))) {
      try {
        return ServiceRequestMessage.fromJson(map);
      } catch (_) {}
    }
    // Shape B: { message: {...} } or { data: {...} }
    for (final key in ['message', 'data']) {
      final inner = map[key];
      if (inner is Map) {
        try {
          return ServiceRequestMessage.fromJson(
            Map<String, dynamic>.from(inner),
          );
        } catch (_) {}
      }
    }
    return null;
  }

  /// Firebase Auth custom token so RTDB rules can match auth.uid to room members.
  Future<Map<String, dynamic>?> fetchFirebaseCustomToken() async {
    final result = await _wrap(
      () => ApiClient.dio.post('/firebase/custom-token'),
    );
    if (result['success'] != true) return null;
    final data = result['data'];
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return null;
  }
}
