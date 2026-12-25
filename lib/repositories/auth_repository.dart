// ignore_for_file: empty_catches

import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/pages/ai_chat/ai_shopping_chat_page.dart';

class AuthRepository {
  final FlutterSecureStorage storage = const FlutterSecureStorage();
  Future<Map<String, dynamic>>? _inFlightGetCurrentUser;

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
    } catch (_) {}
  }

  /// The phone may still be signed into Firebase as the previous account.
  /// Chat rules only allow the two members, so this account must replace that user.
  Future<void> _alignFirebaseToThisAccount() async {
    try {
      FirebaseAuthService.forgetAlignedUser();
      await FirebaseAuthService.ensureSignedInForAppUser();
    } catch (_) {}
  }

  Future<void> _clearUserSnapshot() async {
    try {
      await storage.delete(key: 'userData');
      await storage.delete(key: 'user_role_hint');
      await storage.delete(key: 'isLogged');
    } catch (_) {}
  }

  Future<Map<String, dynamic>> login(
    String phone,
    String password, {
    String? fcmToken,
  }) async {
    final watch = Stopwatch()..start();
    try {
      final payload = <String, dynamic>{
        'number_phone': phone,
        'password': password,
      };
      // When migration is on, tell the API this is the consumer app so drivers
      // are rejected server-side. When TEMP in-app driver mode is on, omit
      // `app` (same as the dedicated driver app) so drivers can log in here.
      if (DriverAppMigrationConfig.isEnabled) {
        payload['app'] = 'client';
      }
      if (fcmToken != null && fcmToken.length >= 20) {
        payload['fcm_token'] = fcmToken;
      }
      final res = await ApiClient.dio.post(
        '/login',
        data: payload,
      );

      final data = res.data;
      final token = data['token'];

      if (token == null) {
        return {'success': false, 'error_key': 'auth.errors.no_token'};
      }

      final user = data['user'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(data['user'])
          : null;
      final roleName = _extractRoleName(user);
      // Never keep a store-owner session inside the consumer client app.
      if (roleName == 'business_owner' ||
          roleName == 'store_owner' ||
          roleName == 'vendor') {
        try {
          await SecureStorage.deleteToken();
        } catch (_) {}
        await _clearUserSnapshot();
        return {
          'success': false,
          'error_key': 'auth.owner_portal_required',
        };
      }

      if (user != null &&
          user['status']?.toString().toLowerCase() == 'banned') {
        try {
          await SecureStorage.deleteToken();
        } catch (_) {}
        await _clearUserSnapshot();
        return {
          'success': false,
          'error_key': 'auth.account_banned',
        };
      }

      await SecureStorage.setToken(token);
      await ApiClient.setAuthHeader();
      await _persistUserSnapshot(user: user);
      await _alignFirebaseToThisAccount();

      return {
        'success': true,
        'message_key': data['message_key'] ?? 'auth.success.login',
        'token': token,
        'user': data['user'],
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> registerClient({
    required String name,
    required String phone,
    required String password,
    required String passwordConfirmation,
    required String firebaseUid,
    String? otpProvider,
    String? otpChannel,
  }) async {
    final watch = Stopwatch()..start();
    try {
      final res = await ApiClient.dio.post(
        '/client-register',
        data: {
          'name': name,
          'number_phone': phone,
          'password': password,
          'password_confirmation': passwordConfirmation,
          'firebase_uid': firebaseUid,
          if (otpProvider != null) 'otp_provider': otpProvider,
          if (otpChannel != null) 'otp_channel': otpChannel,
        },
      );

      final data = res.data;

      if (data == null) {
        return {'success': false, 'error_key': 'error.no_response'};
      }

      final token = data['token'] ?? data['access_token'];

      if (token == null) {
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
      await _alignFirebaseToThisAccount();

      return {
        'success': true,
        'message_key': data['message_key'] ?? 'auth.success.register',
        'token': token,
        'user': data['user'] ?? data['data'] ?? {},
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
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
    String? otpProvider,
    String? otpChannel,
  }) async {
    final watch = Stopwatch()..start();
    try {
      final formData = FormData.fromMap({
        'name': name,
        'number_phone': phone,
        'password': password,
        'password_confirmation': passwordConfirmation,
        'firebase_uid': firebaseUid,
        if (otpProvider != null) 'otp_provider': otpProvider,
        if (otpChannel != null) 'otp_channel': otpChannel,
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
        await _alignFirebaseToThisAccount();

        return {
          'success': true,
          'message_key':
              data['message_key'] ?? 'auth.success.delivery_register',
          'user': data['user'] ?? {},
          'token': token,
        };
      } else {
        return {
          'success': false,
          'error_key':
              data['error_key'] ??
              data['message_key'] ??
              'auth.errors.register_failed',
        };
      }
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> getCurrentUser({
    String caller = 'unknown',
  }) async {
    if (_inFlightGetCurrentUser != null) {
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
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get('/me');

      if (res.data != null) {
        return {
          'success': true,
          'message_key': 'auth.success.user_fetched',
          'data': res.data,
        };
      } else {
        return {'success': false, 'error_key': 'auth.errors.user_not_found'};
      }
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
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
    try {
      await FirebaseAuthService.signOut();
    } catch (_) {}
    // AI shopping chat is cached on-device — wipe it so the next session
    // (or another account) never sees the previous conversation.
    try {
      await AiShoppingChatPage.clearPersistedSession();
    } catch (_) {}

    return {'success': true, 'message_key': 'auth.success.logout'};
  }

  Future<Map<String, dynamic>> getBusinessTypes() async {
    try {
      final res = await ApiClient.dio.get('/business-types');
      return {
        'success': true,
        'message_key': 'auth.success.business_types_fetched',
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

      return {
        'success': true,
        'message_key': 'auth.success.business_owners_fetched',
        'data': owners,
      };
    } on DioException catch (e) {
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

  Future<Map<String, dynamic>> getWeighableStore() async {
    try {
      final res = await ApiClient.dio.get('/weighable-store');
      final data = res.data;
      if (data is Map<String, dynamic> &&
          data['success'] == true &&
          data['data'] is Map) {
        return {
          'success': true,
          'data': Map<String, dynamic>.from(data['data'] as Map),
        };
      }
      return {
        'success': false,
        'error_key': data is Map
            ? (data['error_key']?.toString() ?? 'error.not_found')
            : 'error.not_found',
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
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
    int typeId, {
    String? languageCode,
  }) async {
    try {
      final options = Options(
        headers: languageCode != null && languageCode.isNotEmpty
            ? {'Accept-Language': languageCode}
            : null,
      );
      final endpoint = '/business-types/$typeId/subcategories';

      final res = await ApiClient.dio.get(endpoint, options: options);
      final data = res.data;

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
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  static const int ownersPageSize = 10;

  /// GET /business-types/{typeId}/owners (no subcategory — supermarket style).
  Future<Map<String, dynamic>> getOwnersByType({
    required int typeId,
    int page = 1,
    int perPage = ownersPageSize,
  }) async {
    try {
      final res = await ApiClient.dio.get(
        '/business-types/$typeId/owners',
        queryParameters: {
          'page': page,
          'per_page': perPage,
        },
      );
      final data = res.data;

      if (data is Map<String, dynamic>) {
        final payload = data['data'];
        if (payload is Map<String, dynamic>) {
          final owners = payload['data'] is List
              ? payload['data'] as List<dynamic>
              : <dynamic>[];

          final currentPage =
              int.tryParse(payload['current_page']?.toString() ?? '') ?? page;
          final lastPage =
              int.tryParse(payload['last_page']?.toString() ?? '') ?? currentPage;
          final hasMore = payload['next_page_url'] != null ||
              currentPage < lastPage;

          return {
            'success': data['success'] == true,
            'message_key':
                data['message_key'] ?? 'auth.success.business_owners_fetched',
            'data': owners,
            'pagination': payload,
            'page': currentPage,
            'has_more': hasMore,
          };
        }

        return {
          'success': data['success'] == true,
          'data': data['data'] is List ? data['data'] : <dynamic>[],
          'has_more': false,
          'page': page,
        };
      }

      return {
        'success': false,
        'error_key': 'error.unknown',
        'data': <dynamic>[],
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': e.response?.data is Map
            ? (e.response!.data['error_key']?.toString() ?? 'error.unknown')
            : 'error.unknown',
        'data': <dynamic>[],
      };
    } catch (_) {
      return {
        'success': false,
        'error_key': 'error.unknown',
        'data': <dynamic>[],
      };
    }
  }

  /// GET /business-types/{typeId}/subcategories/{subcategoryId}/owners
  /// page + per_page=10 (same pattern as notifications).
  Future<Map<String, dynamic>> getOwnersByTypeAndSubcategory({
    required int typeId,
    required int subcategoryId,
    int page = 1,
    int perPage = ownersPageSize,
  }) async {
    try {
      final res = await ApiClient.dio.get(
        '/business-types/$typeId/subcategories/$subcategoryId/owners',
        queryParameters: {
          'page': page,
          'per_page': perPage,
        },
      );
      final data = res.data;

      if (data is Map<String, dynamic>) {
        final payload = data['data'];
        if (payload is Map<String, dynamic>) {
          final owners = payload['data'] is List
              ? payload['data'] as List<dynamic>
              : <dynamic>[];

          final currentPage =
              int.tryParse(payload['current_page']?.toString() ?? '') ?? page;
          final lastPage =
              int.tryParse(payload['last_page']?.toString() ?? '') ?? currentPage;
          final hasMore = payload['next_page_url'] != null ||
              currentPage < lastPage;

          return {
            'success': data['success'] == true,
            'message_key':
                data['message_key'] ?? 'auth.success.business_owners_fetched',
            'data': owners,
            'pagination': payload,
            'page': currentPage,
            'has_more': hasMore,
          };
        }

        return {
          'success': data['success'] == true,
          'message_key':
              data['message_key'] ?? 'auth.success.business_owners_fetched',
          'data': <dynamic>[],
          'page': page,
          'has_more': false,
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

  Future<Map<String, dynamic>> getBusinessProducts(String businessId) async {
    try {
      final res = await ApiClient.dio.get('/business/$businessId/products');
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

  /// Light Uniqque Market hub tiles (name + image), no product list.
  Future<Map<String, dynamic>> getBusinessCatalogHub(String businessId) async {
    try {
      final res = await ApiClient.dio.get('/business/$businessId/catalog-hub');
      final responseData = res.data as Map<String, dynamic>;

      return {
        'success': responseData['success'] == true,
        'message_key': responseData['message_key'] ?? 'catalog.hub_fetched',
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

  /// Products for one market hub / department only.
  Future<Map<String, dynamic>> getBusinessCatalogHubProducts({
    required String businessId,
    required String hubName,
  }) async {
    try {
      final encoded = Uri.encodeComponent(hubName);
      final res = await ApiClient.dio.get(
        '/business/$businessId/catalog-hub/$encoded/products',
      );
      final responseData = res.data as Map<String, dynamic>;

      return {
        'success': responseData['success'] == true,
        'message_key':
            responseData['message_key'] ?? 'auth.success.products_fetched',
        'hub': responseData['hub']?.toString() ?? hubName,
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

  Future<Map<String, dynamic>> getBusinessPacks(String businessId) async {
    try {
      final res = await ApiClient.dio.get('/business/$businessId/packs');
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

  Future<Map<String, dynamic>> getBusinessActiveOffers(
    String businessId,
  ) async {
    try {
      final res = await ApiClient.dio.get(
        '/business/$businessId/active-offers',
      );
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
      try {
        await AiShoppingChatPage.clearPersistedSession();
      } catch (_) {}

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
    String? otpProvider,
    String? otpChannel,
  }) async {
    try {
      final data = {
        'firebase_uid': firebaseUid,
        'purpose': purpose,
        'phone': phone,
        if (userId != null) 'user_id': userId,
        if (oldPhone != null) 'old_phone': oldPhone,
        if (otpProvider != null) 'otp_provider': otpProvider,
        if (otpChannel != null) 'otp_channel': otpChannel,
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
