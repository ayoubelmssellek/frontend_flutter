// ignore_for_file: empty_catches

import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/secure_storage.dart';

class AuthRepository {
  final FlutterSecureStorage storage = const FlutterSecureStorage();
  Future<Map<String, dynamic>>? _inFlightGetCurrentUser;

  void _logAuthFlow(String message) {
    if (kDebugMode) {
      debugPrint('[AUTH_FLOW] $message');
    }
  }

  String? _extractRoleName(Map<String, dynamic>? user) {
    if (user == null) return null;

    final direct = user['role_name']?.toString().trim();
    if (direct != null && direct.isNotEmpty) return direct.toLowerCase();

    final role = user['role'];
    if (role is Map<String, dynamic>) {
      final nested = role['name']?.toString().trim();
      if (nested != null && nested.isNotEmpty) return nested.toLowerCase();
    } else if (role is String && role.trim().isNotEmpty) {
      return role.trim().toLowerCase();
    }

    return null;
  }

  Future<void> _persistUserSnapshot({
    Map<String, dynamic>? user,
    String? fallbackRole,
  }) async {
    try {
      final roleName = _extractRoleName(user) ?? fallbackRole?.toLowerCase();
      _logAuthFlow(
        'persist snapshot start hasUser=${user != null && user.isNotEmpty} role=$roleName',
      );

      if (user != null && user.isNotEmpty) {
        await storage.write(key: 'userData', value: json.encode(user));
      } else {
        // Avoid keeping stale cached profiles from previous accounts.
        await storage.delete(key: 'userData');
      }

      if (roleName != null && roleName.isNotEmpty) {
        await storage.write(key: 'user_role_hint', value: roleName);
      }

      await storage.write(key: 'isLogged', value: 'true');
      _logAuthFlow('persist snapshot done');
    } catch (_) {}
  }

  Future<void> _clearUserSnapshot() async {
    try {
      _logAuthFlow('clear snapshot start');
      await storage.delete(key: 'userData');
      await storage.delete(key: 'user_role_hint');
      await storage.delete(key: 'isLogged');
      _logAuthFlow('clear snapshot done');
    } catch (_) {}
  }

  Future<Map<String, dynamic>> login(String phone, String password) async {
    final watch = Stopwatch()..start();
    try {
      _logAuthFlow('login request start phone=$phone');
      final res = await ApiClient.dio.post(
        '/login',
        data: {'number_phone': phone, 'password': password},
      );

      final data = res.data;
      final token = data['token'];

      if (token == null) {
        _logAuthFlow('login failed: token missing');
        return {'success': false, 'error_key': 'auth.errors.no_token'};
      }

      await SecureStorage.setToken(token);
      await ApiClient.setAuthHeader();
      final user = data['user'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data['user'])
          : null;
      await _persistUserSnapshot(user: user);
      _logAuthFlow(
        'login success role=${_extractRoleName(user)} elapsed=${watch.elapsedMilliseconds}ms',
      );

      return {
        'success': true,
        'message_key': data['message_key'] ?? 'auth.success.login',
        'token': token,
        'user': data['user'],
      };
    } on DioException catch (e) {
      _logAuthFlow(
        'login dio error status=${e.response?.statusCode} elapsed=${watch.elapsedMilliseconds}ms',
      );
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      _logAuthFlow('login socket error elapsed=${watch.elapsedMilliseconds}ms');
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      _logAuthFlow(
        'login generic error elapsed=${watch.elapsedMilliseconds}ms',
      );
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> registerClient({
    required String name,
    required String phone,
    required String password,
    required String passwordConfirmation,
    required String firebaseUid,
  }) async {
    final watch = Stopwatch()..start();
    try {
      _logAuthFlow('client register start phone=$phone');
      final res = await ApiClient.dio.post(
        '/client-register',
        data: {
          'name': name,
          'number_phone': phone,
          'password': password,
          'password_confirmation': passwordConfirmation,
          'firebase_uid': firebaseUid,
        },
      );

      final data = res.data;

      if (data == null) {
        _logAuthFlow('client register failed: empty response');
        return {'success': false, 'error_key': 'error.no_response'};
      }

      final token = data['token'] ?? data['access_token'];

      if (token == null) {
        _logAuthFlow('client register failed: token missing');
        return {
          'success': false,
          'error_key': data['error_key'] ?? 'auth.errors.no_token',
        };
      }

      await SecureStorage.setToken(token);
      await ApiClient.setAuthHeader();
      final user = data['user'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data['user'])
          : (data['data'] is Map<String, dynamic>
                ? Map<String, dynamic>.from(data['data'])
                : null);
      await _persistUserSnapshot(user: user, fallbackRole: 'client');
      _logAuthFlow(
        'client register success role=${_extractRoleName(user) ?? 'client'} elapsed=${watch.elapsedMilliseconds}ms',
      );

      return {
        'success': true,
        'message_key': data['message_key'] ?? 'auth.success.register',
        'token': token,
        'user': data['user'] ?? data['data'] ?? {},
      };
    } on DioException catch (e) {
      _logAuthFlow(
        'client register dio error status=${e.response?.statusCode} elapsed=${watch.elapsedMilliseconds}ms',
      );
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      _logAuthFlow(
        'client register socket error elapsed=${watch.elapsedMilliseconds}ms',
      );
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      _logAuthFlow(
        'client register generic error elapsed=${watch.elapsedMilliseconds}ms',
      );
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> registerDeliveryDriverWithFirebase({
    required String name,
    required String phone,
    required String password,
    required String passwordConfirmation,
    required String firebaseUid,
    File? avatar,
  }) async {
    final watch = Stopwatch()..start();
    try {
      _logAuthFlow('driver register start phone=$phone');
      final formData = FormData.fromMap({
        'name': name,
        'number_phone': phone,
        'password': password,
        'password_confirmation': passwordConfirmation,
        'firebase_uid': firebaseUid,
      });

      if (avatar != null) {
        try {
          if (await avatar.exists()) {
            formData.files.add(
              MapEntry(
                'avatar',
                await MultipartFile.fromFile(
                  avatar.path,
                  filename:
                      'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
                ),
              ),
            );
          } else {}
        } catch (e) {}
      }

      final res = await ApiClient.dio.post(
        '/delivery-driver-register',
        data: formData,
      );

      final data = res.data;

      if (data['success'] == true) {
        final token = data['token']?.toString();

        if (token == null || token.isEmpty) {
          _logAuthFlow('driver register failed: token missing');
          return {
            'success': false,
            'error_key': data['error_key'] ?? 'auth.errors.no_token',
          };
        }

        await SecureStorage.setToken(token);
        await ApiClient.setAuthHeader();
        final user = data['user'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(data['user'])
            : null;
        await _persistUserSnapshot(user: user, fallbackRole: 'delivery_driver');
        _logAuthFlow(
          'driver register success role=${_extractRoleName(user) ?? 'delivery_driver'} elapsed=${watch.elapsedMilliseconds}ms',
        );

        return {
          'success': true,
          'message_key':
              data['message_key'] ?? 'auth.success.delivery_register',
          'user': data['user'] ?? {},
          'token': token,
        };
      } else {
        _logAuthFlow(
          'driver register failed by api error_key=${data['error_key'] ?? data['message_key']} elapsed=${watch.elapsedMilliseconds}ms',
        );
        return {
          'success': false,
          'error_key':
              data['error_key'] ??
              data['message_key'] ??
              'auth.errors.register_failed',
        };
      }
    } on DioException catch (e) {
      _logAuthFlow(
        'driver register dio error status=${e.response?.statusCode} elapsed=${watch.elapsedMilliseconds}ms',
      );
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      _logAuthFlow(
        'driver register socket error elapsed=${watch.elapsedMilliseconds}ms',
      );
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      _logAuthFlow(
        'driver register generic error elapsed=${watch.elapsedMilliseconds}ms',
      );
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getCurrentUser({
    String caller = 'unknown',
  }) async {
    if (_inFlightGetCurrentUser != null) {
      if (kDebugMode) {
        debugPrint('[HOME_API][/me][JOIN] caller=$caller');
      }
      return await _inFlightGetCurrentUser!;
    }

    final future = _performGetCurrentUser(caller);
    _inFlightGetCurrentUser = future;

    try {
      return await future;
    } finally {
      if (identical(_inFlightGetCurrentUser, future)) {
        _inFlightGetCurrentUser = null;
      }
    }
  }

  Future<Map<String, dynamic>> _performGetCurrentUser(String caller) async {
    final watch = Stopwatch()..start();
    try {
      if (kDebugMode) {
        debugPrint('[HOME_API][/me][START] caller=$caller');
      }
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get('/me');

      if (res.data != null) {
        if (kDebugMode) {
          debugPrint(
            '[HOME_API][/me][SUCCESS] caller=$caller status=${res.statusCode} elapsed=${watch.elapsedMilliseconds}ms',
          );
        }
        return {
          'success': true,
          'message_key': 'auth.success.user_fetched',
          'data': res.data,
        };
      } else {
        if (kDebugMode) {
          debugPrint(
            '[HOME_API][/me][EMPTY] caller=$caller elapsed=${watch.elapsedMilliseconds}ms',
          );
        }
        return {'success': false, 'error_key': 'auth.errors.user_not_found'};
      }
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[HOME_API][/me][DIO_ERROR] caller=$caller status=${e.response?.statusCode} elapsed=${watch.elapsedMilliseconds}ms',
        );
      }
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      if (kDebugMode) {
        debugPrint(
          '[HOME_API][/me][NO_INTERNET] caller=$caller elapsed=${watch.elapsedMilliseconds}ms',
        );
      }
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[HOME_API][/me][ERROR] caller=$caller elapsed=${watch.elapsedMilliseconds}ms error=$e',
        );
      }
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> updateFcmToken(String fcmToken) async {
    try {
      final res = await ApiClient.dio.post(
        '/update-fcm-token',
        data: {'fcm_token': fcmToken},
      );

      final data = res.data;
      return {
        'success': data['success'] ?? true,
        'message_key': data['message_key'] ?? 'auth.success.fcm_updated',
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> logout() async {
    try {
      await ApiClient.dio.post('/logout');
    } on DioException catch (e) {
      // Continue with local cleanup
    } catch (e) {
      // Continue with local cleanup
    }

    await storage.delete(key: 'token');
    await SecureStorage.deleteToken();
    await _clearUserSnapshot();
    ApiClient.clearAuthHeader();

    return {'success': true, 'message_key': 'auth.success.logout'};
  }

  Future<Map<String, dynamic>> getBusinessTypes() async {
    try {
      final res = await ApiClient.dio.get('/business-types');
      if (kDebugMode) {
        debugPrint('[API][GET /business-types] status=${res.statusCode}');
        debugPrint('[API][GET /business-types] data=${res.data}');
      }
      return {
        'success': true,
        'message_key': 'auth.success.business_types_fetched',
        'data': res.data,
      };
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[API][GET /business-types][ERROR] status=${e.response?.statusCode}',
        );
        debugPrint(
          '[API][GET /business-types][ERROR] data=${e.response?.data}',
        );
        debugPrint('[API][GET /business-types][ERROR] message=${e.message}');
      }
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getBusinessOwners() async {
    try {
      final businessTypesRes = await ApiClient.dio.get('/business-types');
      final rawBusinessTypes = businessTypesRes.data;

      final businessTypes = rawBusinessTypes is List
          ? rawBusinessTypes
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];

      final ownersById = <int, Map<String, dynamic>>{};
      final ownerCategoriesById = <int, Set<String>>{};

      for (final businessType in businessTypes) {
        final typeId = int.tryParse(businessType['id']?.toString() ?? '');
        if (typeId == null) continue;

        final typeName = businessType['type_name']?.toString() ?? 'General';

        dynamic subcategoriesData;
        try {
          final subcategoriesRes = await ApiClient.dio.get(
            '/business-types/$typeId/subcategories',
          );
          subcategoriesData = subcategoriesRes.data;
        } on DioException {
          continue;
        }

        final subcategories =
            subcategoriesData is Map<String, dynamic> &&
                subcategoriesData['data'] is List
            ? (subcategoriesData['data'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
            : <Map<String, dynamic>>[];

        for (final subcategory in subcategories) {
          final subcategoryId = int.tryParse(
            subcategory['id']?.toString() ?? '',
          );
          if (subcategoryId == null) continue;

          final subcategoryName = subcategory['name']?.toString() ?? '';
          int page = 1;

          while (true) {
            dynamic ownersData;
            try {
              final ownersRes = await ApiClient.dio.get(
                '/business-types/$typeId/subcategories/$subcategoryId/owners',
                queryParameters: {'page': page, 'per_page': 100},
              );
              ownersData = ownersRes.data;
            } on DioException {
              break;
            }

            if (ownersData is! Map<String, dynamic>) {
              break;
            }

            final payload = ownersData['data'];
            final owners =
                payload is Map<String, dynamic> && payload['data'] is List
                ? (payload['data'] as List)
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList()
                : <Map<String, dynamic>>[];

            for (final owner in owners) {
              final ownerId = int.tryParse(owner['id']?.toString() ?? '');
              if (ownerId == null) continue;

              final normalizedOwner = <String, dynamic>{
                ...owner,
                'business_type':
                    owner['business_type']?.toString().isNotEmpty == true
                    ? owner['business_type']
                    : typeName,
              };

              if (ownersById.containsKey(ownerId)) {
                ownersById[ownerId]!.addAll(normalizedOwner);
              } else {
                ownersById[ownerId] = normalizedOwner;
              }

              if (subcategoryName.isNotEmpty) {
                ownerCategoriesById
                    .putIfAbsent(ownerId, () => <String>{})
                    .add(subcategoryName);
              }
            }

            if (payload is! Map<String, dynamic>) {
              break;
            }

            final currentPage =
                int.tryParse(payload['current_page']?.toString() ?? '') ?? page;
            final lastPage =
                int.tryParse(payload['last_page']?.toString() ?? '') ??
                currentPage;
            if (currentPage >= lastPage) {
              break;
            }
            page = currentPage + 1;
          }
        }
      }

      final owners =
          ownersById.entries.map((entry) {
            final ownerId = entry.key;
            final owner = <String, dynamic>{...entry.value};

            final mergedCategories = <String>{};
            final existingCategories = owner['categories'];
            if (existingCategories is List) {
              for (final category in existingCategories) {
                final value = category?.toString();
                if (value != null && value.isNotEmpty) {
                  mergedCategories.add(value);
                }
              }
            }
            mergedCategories.addAll(ownerCategoriesById[ownerId] ?? <String>{});

            owner['categories'] = mergedCategories.toList();
            owner['business_type'] =
                owner['business_type']?.toString().isNotEmpty == true
                ? owner['business_type']
                : 'General';

            return owner;
          }).toList()..sort(
            (a, b) => (a['business_name']?.toString() ?? '').compareTo(
              b['business_name']?.toString() ?? '',
            ),
          );

      if (kDebugMode) {
        debugPrint(
          '[API][GET business owners via discovery] total=${owners.length}',
        );
      }

      return {
        'success': true,
        'message_key': 'auth.success.business_owners_fetched',
        'data': owners,
      };
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[API][GET business owners via discovery][ERROR] status=${e.response?.statusCode}',
        );
        debugPrint(
          '[API][GET business owners via discovery][ERROR] data=${e.response?.data}',
        );
        debugPrint(
          '[API][GET business owners via discovery][ERROR] message=${e.message}',
        );
      }
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getBusinessesByIds(List<int> ids) async {
    try {
      final normalizedIds = ids.where((id) => id > 0).toSet().toList();

      if (normalizedIds.isEmpty) {
        return {
          'success': true,
          'message_key': 'auth.success.business_owners_fetched',
          'data': <dynamic>[],
        };
      }

      final res = await ApiClient.dio.get(
        '/businesses',
        queryParameters: {'ids': normalizedIds.join(',')},
      );

      final data = res.data;
      final businesses = data is Map<String, dynamic> && data['data'] is List
          ? data['data'] as List<dynamic>
          : <dynamic>[];

      return {
        'success': true,
        'message_key': 'auth.success.business_owners_fetched',
        'data': businesses,
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getBusinessById(int id) async {
    if (id <= 0) {
      return {'success': false, 'error_key': 'error.invalid_data'};
    }

    final result = await getBusinessesByIds([id]);
    if (result['success'] != true) {
      return result;
    }

    final list = result['data'];
    if (list is List && list.isNotEmpty) {
      return {
        'success': true,
        'message_key':
            result['message_key'] ?? 'auth.success.business_owners_fetched',
        'data': list.first,
      };
    }

    return {'success': false, 'error_key': 'error.not_found'};
  }

  Future<Map<String, dynamic>> searchBusinesses({
    required String query,
    int? typeId,
    double? minRating,
    String sort = 'relevance',
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final Map<String, dynamic> params = {
        'page': page,
        'per_page': perPage,
        'sort': sort,
      };
      if (query.isNotEmpty) params['q'] = query;
      if (typeId != null) params['type_id'] = typeId;
      if (minRating != null && minRating > 0) params['min_rating'] = minRating;

      final res = await ApiClient.dio.get(
        '/businesses/search',
        queryParameters: params,
      );
      final data = res.data;

      if (kDebugMode) {
        debugPrint(
          '[API][GET /businesses/search?q=$query] status=${res.statusCode}',
        );
      }

      if (data is Map<String, dynamic>) {
        return {
          'success': data['success'] == true,
          'data': data['data'] is List
              ? data['data'] as List<dynamic>
              : <dynamic>[],
          'pagination': data['pagination'],
          'query': data['query'],
        };
      }
      return {'success': false, 'error_key': 'error.unknown'};
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> searchAll({
    required String query,
    int limit = 8,
  }) async {
    try {
      final res = await ApiClient.dio.get(
        '/search',
        queryParameters: {'q': query, 'limit': limit},
      );

      final data = res.data;
      if (kDebugMode) {
        debugPrint(
          '[API][GET /search?q=$query&limit=$limit] status=${res.statusCode}',
        );
      }

      if (data is Map<String, dynamic>) {
        return {
          'success': data['success'] == true,
          'query': data['query']?.toString() ?? query,
          'results': data['results'] is Map<String, dynamic>
              ? data['results'] as Map<String, dynamic>
              : <String, dynamic>{},
          'trending': data['trending'] is Map<String, dynamic>
              ? data['trending'] as Map<String, dynamic>
              : <String, dynamic>{},
          'counts': data['counts'] is Map<String, dynamic>
              ? data['counts'] as Map<String, dynamic>
              : <String, dynamic>{},
        };
      }

      return {'success': false, 'error_key': 'error.unknown'};
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getSubcategoriesByBusinessType(
    int typeId,
  ) async {
    try {
      final res = await ApiClient.dio.get(
        '/business-types/$typeId/subcategories',
      );
      final data = res.data;

      if (kDebugMode) {
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories] status=${res.statusCode}',
        );
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories] data=$data',
        );
      }

      if (data is Map<String, dynamic>) {
        return {
          'success': data['success'] == true,
          'message_key':
              data['message_key'] ?? 'auth.success.subcategories_fetched',
          'data': data['data'] is List
              ? data['data'] as List<dynamic>
              : <dynamic>[],
          'business_type': data['business_type'],
        };
      }

      return {'success': false, 'error_key': 'error.unknown'};
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories][ERROR] status=${e.response?.statusCode}',
        );
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories][ERROR] data=${e.response?.data}',
        );
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories][ERROR] message=${e.message}',
        );
      }
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getOwnersByTypeAndSubcategory({
    required int typeId,
    required int subcategoryId,
    int page = 1,
  }) async {
    try {
      final res = await ApiClient.dio.get(
        '/business-types/$typeId/subcategories/$subcategoryId/owners',
        queryParameters: {'page': page},
      );
      final data = res.data;
      if (kDebugMode) {
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories/$subcategoryId/owners?page=$page] status=${res.statusCode}',
        );
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories/$subcategoryId/owners?page=$page] data=$data',
        );
      }

      if (data is Map<String, dynamic>) {
        final payload = data['data'];
        if (payload is Map<String, dynamic>) {
          final owners = payload['data'] is List
              ? payload['data'] as List<dynamic>
              : <dynamic>[];
          return {
            'success': data['success'] == true,
            'message_key':
                data['message_key'] ?? 'auth.success.business_owners_fetched',
            'data': owners,
            'pagination': payload,
          };
        }

        return {
          'success': data['success'] == true,
          'message_key':
              data['message_key'] ?? 'auth.success.business_owners_fetched',
          'data': <dynamic>[],
        };
      }

      return {'success': false, 'error_key': 'error.unknown'};
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories/$subcategoryId/owners?page=$page][ERROR] status=${e.response?.statusCode}',
        );
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories/$subcategoryId/owners?page=$page][ERROR] data=${e.response?.data}',
        );
        debugPrint(
          '[API][GET /business-types/$typeId/subcategories/$subcategoryId/owners?page=$page][ERROR] message=${e.message}',
        );
      }
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getBusinessProducts(String businessId) async {
    try {
      final res = await ApiClient.dio.get('/business/$businessId/products');
      debugPrint('[getBusinessProducts] status=${res.statusCode} body=${res.data}');
      final responseData = res.data as Map<String, dynamic>;

      return {
        'success': responseData['success'] ?? true,
        'message_key':
            responseData['message_key'] ?? 'auth.success.products_fetched',
        'data':
            responseData['data'] as List<dynamic>, // Just the products array
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getBusinessPacks(String businessId) async {
    try {
      final res = await ApiClient.dio.get('/business/$businessId/packs');
      debugPrint('[getBusinessPacks] status=${res.statusCode} body=${res.data}');
      final responseData = res.data as Map<String, dynamic>;

      return {
        'success': responseData['success'] ?? true,
        'message_key':
            responseData['message_key'] ?? 'auth.success.packs_fetched',
        'data': responseData['data'] as List<dynamic>,
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getBusinessActiveOffers(String businessId) async {
    try {
      final res = await ApiClient.dio.get('/business/$businessId/active-offers');
      debugPrint('[getBusinessActiveOffers] status=${res.statusCode} body=${res.data}');
      final responseData = res.data as Map<String, dynamic>;

      return {
        'success': responseData['success'] ?? true,
        'message_key':
            responseData['message_key'] ?? 'auth.success.offers_fetched',
        'data': responseData['data'] is List
            ? responseData['data'] as List<dynamic>
            : <dynamic>[],
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> forgotPassword(String phoneNumber) async {
    try {
      final res = await ApiClient.dio.post(
        '/forgot-password',
        data: {'number_phone': phoneNumber},
      );

      final data = res.data;
      return {
        'success': true,
        'message_key': data['message_key'] ?? 'auth.success.otp_sent',
        'user_id': data['user_id'],
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> resetPassword({
    required int userId,
    required String newPassword,
    required String passwordConfirmation,
  }) async {
    try {
      final res = await ApiClient.dio.post(
        '/reset-password',
        data: {
          'user_id': userId,
          'new_password': newPassword,
          'new_password_confirmation': passwordConfirmation,
        },
      );

      final data = res.data;
      return {
        'success': true,
        'message_key': data['message_key'] ?? 'auth.success.password_reset',
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> updateProfile({
    String? name,
    File? avatar,
  }) async {
    try {
      var formData = FormData();
      formData.fields.add(MapEntry('_method', 'PUT'));

      if (name != null && name.trim().isNotEmpty) {
        formData.fields.add(MapEntry('name', name.trim()));
      }

      if (avatar != null) {
        String fileName = avatar.path.split('/').last;
        formData.files.add(
          MapEntry(
            'avatar',
            await MultipartFile.fromFile(avatar.path, filename: fileName),
          ),
        );
      }

      final res = await ApiClient.dio.post(
        '/update-profile',
        data: formData,
        options: Options(headers: {'Content-Type': 'multipart/form-data'}),
      );

      final data = res.data;
      Map<String, dynamic> userData = {};

      if (data is Map<String, dynamic>) {
        if (data['user'] != null) {
          userData = Map<String, dynamic>.from(data['user']);
        } else if (data['data'] != null) {
          userData = Map<String, dynamic>.from(data['data']);
        } else {
          userData = Map<String, dynamic>.from(data);
          userData.remove('success');
          userData.remove('message');
          userData.remove('message_key');
          userData.remove('error_key');
        }
      }

      return {
        'success': true,
        'message_key': data['message_key'] ?? 'auth.success.profile_updated',
        'data': userData,
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> updateDeliveryProfile({
    required String name,
    File? avatar,
  }) async {
    try {
      var formData = FormData();
      formData.fields.add(MapEntry('_method', 'PUT'));
      formData.fields.add(MapEntry('name', name.trim()));

      if (avatar != null) {
        String fileName = avatar.path.split('/').last;
        formData.files.add(
          MapEntry(
            'avatar',
            await MultipartFile.fromFile(avatar.path, filename: fileName),
          ),
        );
      }

      final res = await ApiClient.dio.post(
        '/update-profile',
        data: formData,
        options: Options(headers: {'Content-Type': 'multipart/form-data'}),
      );

      final data = res.data;
      Map<String, dynamic> userData = {};

      if (data is Map<String, dynamic>) {
        if (data['user'] != null) {
          userData = Map<String, dynamic>.from(data['user']);
        } else if (data['data'] != null) {
          userData = Map<String, dynamic>.from(data['data']);
        } else {
          userData = Map<String, dynamic>.from(data);
          userData.remove('success');
          userData.remove('message');
          userData.remove('message_key');
          userData.remove('error_key');
        }
      }

      return {
        'success': true,
        'message_key': data['message_key'] ?? 'auth.success.profile_updated',
        'data': userData,
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    try {
      final data = {
        'current_password': currentPassword,
        'new_password': newPassword,
        'new_password_confirmation': confirmPassword,
      };

      final res = await ApiClient.dio.post('/change-password', data: data);

      return {
        'success': true,
        'message_key':
            res.data['message_key'] ?? 'auth.success.password_changed',
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  // Future<Map<String, dynamic>> changePhoneNumber({
  //   required String phoneNumber,
  // }) async {
  //   try {
  //     final data = {
  //       'new_number_phone': phoneNumber,
  //     };
  //     final res = await ApiClient.dio.post(
  //       '/change-number-phone',
  //       data: data,
  //     );
  //     return {
  //       'success': true,
  //       'message_key': res.data['message_key'] ?? 'auth.success.otp_sent',
  //       'verification_required': true,
  //     };
  //   } on DioException catch (e) {
  //     return {
  //       'success': false,
  //       'error_key': ErrorMapper.handleDioError(e),
  //     };
  //   } on SocketException {
  //     return {
  //       'success': false,
  //       'error_key': 'error.no_internet',
  //     };
  //   } catch (e) {
  //     return {
  //       'success': false,
  //       'error_key': ErrorMapper.handleGenericError(e),
  //     };
  //   }
  // }

  Future<Map<String, dynamic>> storeClientSubmission({
    required String storeName,
  }) async {
    try {
      final data = {'description': storeName};

      final res = await ApiClient.dio.post('/feature-request', data: data);

      return {
        'success': true,
        'message_key':
            res.data['message_key'] ?? 'auth.success.store_submitted',
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  // Add this to your auth_repository.dart
  Future<Map<String, dynamic>> deactivateAccount({
    required String reason,
  }) async {
    try {
      final res = await ApiClient.dio.post(
        '/deactivate-account', // or '/account/deactivate'
        data: {
          'reason': reason,
          // Optional: You can also send a timestamp for when to delete
          'deactivation_date': DateTime.now().toIso8601String(),
        },
      );
      await storage.delete(key: 'token');
      await SecureStorage.deleteToken();
      await _clearUserSnapshot();
      ApiClient.clearAuthHeader();

      return {
        'success': true,
        'message_key':
            res.data['message_key'] ?? 'deactivate_account.success_message',
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> verifyFirebaseToken({
    required String firebaseUid,
    required String purpose,
    required String phone,
    int? userId,
    String? oldPhone,
  }) async {
    try {
      final data = {
        'firebase_uid': firebaseUid,
        'purpose': purpose,
        'phone': phone,
        if (userId != null) 'user_id': userId,
        if (oldPhone != null) 'old_phone': oldPhone,
      };

      final res = await ApiClient.dio.post(
        '/verify-firebase-token',
        data: data,
      );

      return {
        'success': true,
        'message_key':
            res.data['message_key'] ?? 'auth.success.verification_completed',
        'data': res.data,
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> checkPhoneExists(String phoneNumber) async {
    try {
      final res = await ApiClient.dio.post(
        '/check-phone',
        data: {'number_phone': phoneNumber},
      );

      final data = res.data;
      return {
        'success': true,
        'exists': data['exists'] ?? false,
        'message_key': data['message_key'],
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }
}
