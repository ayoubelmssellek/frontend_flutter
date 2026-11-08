import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/repositories/auth_repository.dart';
import 'package:food_app/services/home_bff_coordinator.dart';
import 'package:food_app/services/home_snap_cache.dart';

/// ✅ Repository Providers
final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository());
final businessRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository());

/// ✅ حالة تسجيل الدخول (true = logged in)
final authStateProvider = StateProvider<bool>((ref) => false);

/// ✅ Login Provider
final loginProvider =
    FutureProvider.family<Map<String, dynamic>, Map<String, String>>((
      ref,
      creds,
    ) async {
  final repo = ref.read(authRepositoryProvider);
      final result = await repo.login(
        creds['number_phone']!,
        creds['password']!,
        fcmToken: creds['fcm_token'],
      );

  if (result['success'] == true) {
    await ApiClient.setAuthHeader();
    ref.read(authStateProvider.notifier).state = true;
  }

  return result;
});

// UPDATED: currentUserProvider that only fetches if logged in
final currentUserProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  try {
    // ✅ CHECK IF USER IS LOGGED IN FIRST
    final isLoggedIn = await SecureStorage.isLoggedIn();
    if (!isLoggedIn) {
      return {
        'success': false,
        'error_key': 'auth.errors.unauthenticated',
        'notLoggedIn': true,
      };
    }

    // ✅ CHECK IF TOKEN EXISTS
    final token = await SecureStorage.getToken();
    if (token == null) {
      return {
        'success': false,
        'error_key': 'auth.errors.unauthenticated',
        'notLoggedIn': true,
      };
    }
    
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.getCurrentUser(caller: 'currentUserProvider');
    
    return result;
  } on SocketException {
    return {'success': false, 'error_key': 'error.no_internet'};
  } catch (e) {
    return {'success': false, 'error_key': 'error.unknown'};
  }
});

/// ✅ Register Client with Firebase Provider
final registerClientProvider =
    FutureProvider.family<Map<String, dynamic>, Map<String, dynamic>>((
      ref,
      creds,
    ) async {
    try {
      final repo = ref.read(authRepositoryProvider);
      
      final result = await repo.registerClient(
        name: creds['name']!,
        phone: creds['phone']!,
        password: creds['password']!,
        passwordConfirmation: creds['password_confirmation']!,
        firebaseUid: creds['firebase_uid']!,
        otpProvider: creds['otp_provider']?.toString(),
        otpChannel: creds['otp_channel']?.toString(),
      );
      
      if (result['success'] == true) {
        ref.read(authStateProvider.notifier).state = true;
      }
      
      return result;
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': 'error.unknown'};
    }
    });

/// ✅ Delivery Driver Register with Firebase Provider
final deliveryDriverRegisterProvider = 
    FutureProvider.family<Map<String, dynamic>, Map<String, dynamic>>((
      ref,
      creds,
    ) async {
    try {
      final repo = ref.read(authRepositoryProvider);
      
      final name = creds['name']?.toString();
      final phone = creds['phone']?.toString();
      final password = creds['password']?.toString();
      final passwordConfirmation = creds['password_confirmation']?.toString();
      final firebaseUid = creds['firebase_uid']?.toString();
      final avatar = creds['avatar'];

      // Validate required fields
      if (name == null || name.isEmpty) {
        return {'success': false, 'error_key': 'validation.name_required'};
      }
      
      if (phone == null || phone.isEmpty) {
        return {'success': false, 'error_key': 'validation.phone_required'};
      }
      
      if (password == null || password.isEmpty) {
          return {
            'success': false,
            'error_key': 'validation.password_required',
          };
      }
      
      if (passwordConfirmation == null || passwordConfirmation.isEmpty) {
          return {
            'success': false,
            'error_key': 'validation.confirm_password_required',
          };
      }
      
      if (firebaseUid == null || firebaseUid.isEmpty) {
          return {
            'success': false,
            'error_key': 'validation.firebase_uid_required',
          };
      }
      
      final result = await repo.registerDeliveryDriverWithFirebase(
        name: name,
        phone: phone,
        password: password,
        passwordConfirmation: passwordConfirmation,
        firebaseUid: firebaseUid,
        avatar: avatar is File ? avatar : null,
        otpProvider: creds['otp_provider']?.toString(),
        otpChannel: creds['otp_channel']?.toString(),
      );
      
      if (result['success'] == true) {
        await ApiClient.setAuthHeader();
        ref.read(authStateProvider.notifier).state = true;
      }
      
      return result;
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
        return {'success': false, 'error_key': 'error.unknown'};
    }
    });
 // deleteAccountProvider

/// ✅ Business Types Provider (SWR: memory snapshot first → no skeleton)
final businessTypesProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  ref.keepAlive();
  final repo = ref.read(businessRepositoryProvider);

  if (HomeBffCoordinator.deferSideFetches) {
    final epoch = HomeSnapCache.businessTypesEpoch;
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (HomeSnapCache.businessTypesEpoch != epoch) {
        return {
          'success': true,
          'message_key': 'auth.success.business_types_fetched',
          'data': HomeSnapCache.businessTypesMemory ?? const <dynamic>[],
          'from_cache': true,
        };
      }
      if (!HomeBffCoordinator.deferSideFetches) break;
    }
  } else {
    final mem = HomeSnapCache.businessTypesMemory;
    if (mem != null && mem.isNotEmpty && HomeSnapCache.businessTypesEpoch > 0) {
      if (!HomeSnapCache.suppressBackgroundRefresh) {
        unawaited(_refreshBusinessTypesSnapshot(ref));
      }
      return {
        'success': true,
        'message_key': 'auth.success.business_types_fetched',
        'data': mem,
        'from_cache': true,
      };
    }
  }

  if (!HomeBffCoordinator.deferSideFetches) {
    final memAfter = HomeSnapCache.businessTypesMemory;
    if (memAfter != null &&
        memAfter.isNotEmpty &&
        HomeSnapCache.businessTypesEpoch > 0) {
      return {
        'success': true,
        'message_key': 'auth.success.business_types_fetched',
        'data': memAfter,
        'from_cache': true,
      };
    }
  }

  final cached = await HomeSnapCache.readJson(HomeSnapCache.businessTypesKey);
  if (cached is List &&
      cached.isNotEmpty &&
      HomeSnapCache.businessTypesEpoch > 0) {
    HomeSnapCache.businessTypesMemory = cached;
    if (!HomeSnapCache.suppressBackgroundRefresh &&
        !HomeBffCoordinator.deferSideFetches) {
      unawaited(_refreshBusinessTypesSnapshot(ref));
    }
    return {
      'success': true,
      'message_key': 'auth.success.business_types_fetched',
      'data': cached,
      'from_cache': true,
    };
  }

  // During /home prime: wait for hydrate — never publish empty "deferred" data
  // (that used to stick forever and hide/skeleton the types grid).
  if (HomeBffCoordinator.deferSideFetches) {
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final memWait = HomeSnapCache.businessTypesMemory;
      if (HomeSnapCache.businessTypesEpoch > 0 &&
          memWait != null &&
          memWait.isNotEmpty) {
        return {
          'success': true,
          'message_key': 'auth.success.business_types_fetched',
          'data': memWait,
          'from_cache': true,
        };
      }
      final disk = await HomeSnapCache.readJson(HomeSnapCache.businessTypesKey);
      if (disk is List && disk.isNotEmpty && HomeSnapCache.businessTypesEpoch > 0) {
        HomeSnapCache.businessTypesMemory = disk;
        return {
          'success': true,
          'message_key': 'auth.success.business_types_fetched',
          'data': disk,
          'from_cache': true,
        };
      }
      if (!HomeBffCoordinator.deferSideFetches) break;
    }
  }

  final result = await repo.getBusinessTypes();
  if (result['success'] == true && result['data'] is List) {
    await HomeSnapCache.writeJson(
      HomeSnapCache.businessTypesKey,
      result['data'],
    );
  }
  return result;
});

Future<Map<String, dynamic>?> _fetchAndStoreBusinessTypes(
  AuthRepository repo,
) async {
  final fresh = await repo.getBusinessTypes();
  if (fresh['success'] != true || fresh['data'] is! List) return null;
  await HomeSnapCache.writeJson(
    HomeSnapCache.businessTypesKey,
    fresh['data'],
  );
  return fresh;
}

Future<void> _refreshBusinessTypesSnapshot(Ref ref) async {
  try {
    final fresh = await _fetchAndStoreBusinessTypes(
      ref.read(businessRepositoryProvider),
    );
    if (fresh == null) return;
    final current = ref.read(businessTypesProvider).valueOrNull;
    if (!_sameJsonList(current?['data'], fresh['data'])) {
      ref.invalidate(businessTypesProvider);
    }
  } catch (_) {}
}

Future<void> refreshBusinessTypesInBackground(WidgetRef ref) async {
  try {
    await _fetchAndStoreBusinessTypes(ref.read(businessRepositoryProvider));
    ref.invalidate(businessTypesProvider);
    await ref.read(businessTypesProvider.future);
  } catch (_) {}
}

bool _sameJsonList(dynamic a, dynamic b) {
  try {
    return jsonEncode(a) == jsonEncode(b);
  } catch (_) {
    return false;
  }
}

/// ✅ Business owners Provider
final businessOwnersProvider = FutureProvider<Map<String, dynamic>>((
  ref,
) async {
  final repo = ref.read(businessRepositoryProvider);
  return await repo.getBusinessOwners();
});

class BusinessesByIdsArgs {
  final List<int> ids;

  BusinessesByIdsArgs(List<int> rawIds)
      : ids = (rawIds.where((id) => id > 0).toSet().toList()..sort());

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! BusinessesByIdsArgs) return false;
    if (ids.length != other.ids.length) return false;
    for (var i = 0; i < ids.length; i++) {
      if (ids[i] != other.ids[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(ids);
}

final businessesByIdsProvider =
    FutureProvider.family<Map<String, dynamic>, BusinessesByIdsArgs>((
      ref,
      args,
    ) async {
      final repo = ref.read(businessRepositoryProvider);
      return await repo.getBusinessesByIds(args.ids);
    });

class SubcategoriesByTypeArgs {
  final int typeId;
  final String? languageCode;

  const SubcategoriesByTypeArgs({required this.typeId, this.languageCode});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SubcategoriesByTypeArgs &&
        other.typeId == typeId &&
        other.languageCode == languageCode;
  }

  @override
  int get hashCode => Object.hash(typeId, languageCode);
}

/// ✅ Subcategories by business type
final subcategoriesProvider = FutureProvider.family<Map<String, dynamic>, int>((
  ref,
  typeId,
) async {
  final repo = ref.read(businessRepositoryProvider);
  return await repo.getSubcategoriesByBusinessType(typeId);
});

/// ✅ Subcategories by business type with localized names
final localizedSubcategoriesProvider =
    FutureProvider.family<Map<String, dynamic>, SubcategoriesByTypeArgs>((
      ref,
      args,
    ) async {
      final repo = ref.read(businessRepositoryProvider);
      return await repo.getSubcategoriesByBusinessType(
        args.typeId,
        languageCode: args.languageCode,
      );
    });

class OwnersBySubcategoryArgs {
  final int typeId;
  final int subcategoryId;

  const OwnersBySubcategoryArgs({
    required this.typeId,
    required this.subcategoryId,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OwnersBySubcategoryArgs &&
        other.typeId == typeId &&
        other.subcategoryId == subcategoryId;
  }

  @override
  int get hashCode => Object.hash(typeId, subcategoryId);
}

class OwnersBySubcategoryState {
  const OwnersBySubcategoryState({
    this.items = const [],
    this.hasMore = false,
    this.isLoadingMore = false,
    this.page = 0,
  });

  final List<Map<String, dynamic>> items;
  final bool hasMore;
  final bool isLoadingMore;
  final int page;

  OwnersBySubcategoryState copyWith({
    List<Map<String, dynamic>>? items,
    bool? hasMore,
    bool? isLoadingMore,
    int? page,
  }) {
    return OwnersBySubcategoryState(
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      page: page ?? this.page,
    );
  }
}

/// Page 1 on open, loadMore on scroll (same pattern as notifications).
class OwnersBySubcategoryNotifier
    extends FamilyAsyncNotifier<OwnersBySubcategoryState, OwnersBySubcategoryArgs> {
  @override
  Future<OwnersBySubcategoryState> build(OwnersBySubcategoryArgs args) async {
    final result = await ref.read(businessRepositoryProvider).getOwnersByTypeAndSubcategory(
          typeId: args.typeId,
          subcategoryId: args.subcategoryId,
          page: 1,
        );

    if (result['success'] != true) {
      return const OwnersBySubcategoryState();
    }

    final raw = result['data'] as List<dynamic>? ?? const [];
    final items = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

    return OwnersBySubcategoryState(
      items: items,
      hasMore: result['has_more'] == true,
      page: 1,
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => build(arg));
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.isLoadingMore) return;

    state = AsyncData(current.copyWith(isLoadingMore: true));

    final nextPage = current.page + 1;
    final result = await ref.read(businessRepositoryProvider).getOwnersByTypeAndSubcategory(
          typeId: arg.typeId,
          subcategoryId: arg.subcategoryId,
          page: nextPage,
        );

    if (result['success'] != true) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
      return;
    }

    final raw = result['data'] as List<dynamic>? ?? const [];
    final nextItems =
        raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

    final existingIds = current.items.map((e) => e['id']?.toString()).toSet();
    final appended = [
      ...current.items,
      ...nextItems.where((i) => !existingIds.contains(i['id']?.toString())),
    ];

    state = AsyncData(
      current.copyWith(
        items: appended,
        hasMore: result['has_more'] == true,
        isLoadingMore: false,
        page: nextPage,
      ),
    );
  }
}

final ownersBySubcategoryProvider = AsyncNotifierProvider.family<
    OwnersBySubcategoryNotifier,
    OwnersBySubcategoryState,
    OwnersBySubcategoryArgs>(OwnersBySubcategoryNotifier.new);

class OwnersByTypeArgs {
  const OwnersByTypeArgs({required this.typeId});

  final int typeId;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OwnersByTypeArgs && other.typeId == typeId;
  }

  @override
  int get hashCode => typeId.hashCode;
}

class OwnersByTypeNotifier
    extends FamilyAsyncNotifier<OwnersBySubcategoryState, OwnersByTypeArgs> {
  @override
  Future<OwnersBySubcategoryState> build(OwnersByTypeArgs args) async {
    final result = await ref.read(businessRepositoryProvider).getOwnersByType(
          typeId: args.typeId,
          page: 1,
        );

    if (result['success'] != true) {
      return const OwnersBySubcategoryState();
    }

    final raw = result['data'] as List<dynamic>? ?? const [];
    final items =
        raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

    return OwnersBySubcategoryState(
      items: items,
      hasMore: result['has_more'] == true,
      page: 1,
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => build(arg));
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.isLoadingMore) return;

    state = AsyncData(current.copyWith(isLoadingMore: true));

    final nextPage = current.page + 1;
    final result = await ref.read(businessRepositoryProvider).getOwnersByType(
          typeId: arg.typeId,
          page: nextPage,
        );

    if (result['success'] != true) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
      return;
    }

    final raw = result['data'] as List<dynamic>? ?? const [];
    final nextItems =
        raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

    final existingIds = current.items.map((e) => e['id']?.toString()).toSet();
    final appended = [
      ...current.items,
      ...nextItems.where((i) => !existingIds.contains(i['id']?.toString())),
    ];

    state = AsyncData(
      OwnersBySubcategoryState(
        items: appended,
        hasMore: result['has_more'] == true,
        page: nextPage,
        isLoadingMore: false,
      ),
    );
  }
}

final ownersByTypeProvider = AsyncNotifierProvider.family<
    OwnersByTypeNotifier,
    OwnersBySubcategoryState,
    OwnersByTypeArgs>(OwnersByTypeNotifier.new);

// Provider for fetching business products
final businessProductsProvider =
    FutureProvider.family<Map<String, dynamic>, String>((
      ref,
      businessId,
    ) async {
  final authRepository = ref.read(authRepositoryProvider);
  return await authRepository.getBusinessProducts(businessId);
});

// Provider for fetching business packs
final businessPacksProvider =
    FutureProvider.family<Map<String, dynamic>, String>((
      ref,
      businessId,
    ) async {
  final authRepository = ref.read(authRepositoryProvider);
  return await authRepository.getBusinessPacks(businessId);
});

// Provider for fetching active offers by business
final businessActiveOffersProvider =
    FutureProvider.family<Map<String, dynamic>, String>((
      ref,
      businessId,
    ) async {
  final authRepository = ref.read(authRepositoryProvider);
  return await authRepository.getBusinessActiveOffers(businessId);
});

/// ✅ Forgot Password Provider
final forgotPasswordProvider =
    FutureProvider.family<Map<String, dynamic>, String>((
      ref,
      phoneNumber,
    ) async {
  final authRepo = ref.read(authRepositoryProvider);
  return await authRepo.forgotPassword(phoneNumber);
});

/// ✅ Reset Password Provider
final resetPasswordProvider =
    FutureProvider.family<Map<String, dynamic>, Map<String, dynamic>>((
      ref,
      data,
    ) async {
  try {
    final authRepo = ref.read(authRepositoryProvider);
    final result = await authRepo.resetPassword(
      userId: int.parse(data['user_id'].toString()),
      newPassword: data['new_password']!,
      passwordConfirmation: data['new_password_confirmation']!,
    );
    return result;
  } on SocketException {
    return {'success': false, 'error_key': 'error.no_internet'};
  } catch (e) {
    return {'success': false, 'error_key': 'error.unknown'};
  }
});
  
/// ✅ Logout Provider
final logoutProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

/// ✅ FCM Token Update Provider for ALL user types
final updateFcmTokenProvider =
    FutureProvider.family<Map<String, dynamic>, String>((ref, token) async {
  final authRepo = ref.read(authRepositoryProvider);
  return await authRepo.updateFcmToken(token);
});

/// 🌐 Language Provider — اللغة الحالية للتطبيق
final languageProvider = StateProvider<String>((ref) => 'en'); // en or ar

/// 📍 Location Allowed Provider — هل المستخدم في الداخلة؟
final locationAllowedProvider = StateProvider<bool>((ref) => false);

/// 🚀 First Launch Provider — أول تشغيل للتطبيق
final firstLaunchProvider = StateProvider<bool>((ref) => true);

/// 🧭 Location Checked Provider — هل تم التحقق من الموقع؟
final locationCheckedProvider = StateProvider<bool>((ref) => false);

/// 🏙️ User Location Provider — المدينة والشارع
final userLocationProvider = StateProvider<Map<String, String>?>(
  (ref) => {'city': 'Unknown', 'street': 'Unknown'},
);

// Add this to your auth_providers.dart file
final appStartProvider = FutureProvider<void>((ref) async {
  // Check if token exists in SecureStorage
  final hasToken = await SecureStorage.isLoggedIn();
  final currentAuthState = ref.read(authStateProvider);
  
  if (!hasToken) {
    if (currentAuthState == true) {
      // Inconsistent state: auth state says logged in, but no token      
      try {
        final authRepo = ref.read(logoutProvider);
        await authRepo.logout();
      } catch (e) {
        // Still reset auth state even if server logout fails
      }
      
      // Always reset auth state to false
      ref.read(authStateProvider.notifier).state = false;
    } else {
      // Consistent state: no token and not logged in
    }
  } else {
    // Token exists - ensure auth state is true
    ref.read(authStateProvider.notifier).state = true;
  }
});

// Profile Update Providers
final updateProfileProvider =
    FutureProvider.family<Map<String, dynamic>, Map<String, dynamic>>((
      ref,
      profileData,
    ) async {
  try {
    final authRepo = ref.read(authRepositoryProvider);
    
    final name = profileData['name'] as String?;
    final avatar = profileData['avatar'] as File?;
    
        final result = await authRepo.updateProfile(name: name, avatar: avatar);
    
    if (result['success'] == true && result['data'] != null) {      
      final currentState = ref.read(profileStateProvider);
      if (currentState.userData != null) {
        final newUserData = Map<String, dynamic>.from(result['data']);
        final updatedUserData = {...currentState.userData!, ...newUserData};
            ref
                .read(profileStateProvider.notifier)
                .updateUserData(updatedUserData);
      } else {
            ref
                .read(profileStateProvider.notifier)
                .updateUserData(Map<String, dynamic>.from(result['data']));
      }
    }
    
    return result;
  } on SocketException {
    return {'success': false, 'error_key': 'error.no_internet'};
  } catch (e) {
        return {'success': false, 'error_key': 'error.unknown'};
  }
});

// Password Change Provider
final changePasswordProvider =
    FutureProvider.family<Map<String, dynamic>, Map<String, dynamic>>((
      ref,
      passwordData,
    ) async {
  try {
    final authRepo = ref.read(authRepositoryProvider);
    
    final currentPassword = passwordData['current_password'] as String;
    final newPassword = passwordData['new_password'] as String;
    final confirmPassword = passwordData['confirm_password'] as String;
    
    final result = await authRepo.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      confirmPassword: confirmPassword,
    );
    
    return result;
  } on SocketException {
    return {'success': false, 'error_key': 'error.no_internet'};
  } catch (e) {
        return {'success': false, 'error_key': 'error.unknown'};
  }
});

// store client submission store name provider
final storeClientSubmissionProvider =
    FutureProvider.family<Map<String, dynamic>, String>((ref, storeName) async {
  try {
    final authRepo = ref.read(authRepositoryProvider);
    final result = await authRepo.storeClientSubmission(
      storeName: storeName,
    );
    return result;
  } on SocketException {
    return {'success': false, 'error_key': 'error.no_internet'};
  } catch (e) {
    return {'success': false, 'error_key': 'error.unknown'};
  }
});
 
final verifyFirebaseTokenProvider =
    FutureProvider.family<Map<String, dynamic>, Map<String, dynamic>>((
      ref,
      data,
    ) async {
    try {
      final repo = ref.read(authRepositoryProvider);
      
      final result = await repo.verifyFirebaseToken(
        firebaseUid: data['firebase_uid']!,
        purpose: data['purpose']!,
        phone: data['phone']!,
        userId: data['user_id'],
        oldPhone: data['old_phone'],
        otpProvider: data['otp_provider']?.toString(),
        otpChannel: data['otp_channel']?.toString(),
      );
      
      return result;
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': 'error.unknown'};
    }
    });

/// ✅ NEW: Check if phone number already exists before sending OTP
final checkPhoneProvider = FutureProvider.family<Map<String, dynamic>, String>((
  ref,
  phoneNumber,
) async {
  try {
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.checkPhoneExists(phoneNumber);
    return result;
  } on SocketException {
    return {'success': false, 'error_key': 'error.no_internet'};
  } catch (e) {
    return {'success': false, 'error_key': 'error.unknown'};
  }
});

// /// ✅ NEW: Change phone number provider
// final changePhoneNumberProvider = FutureProvider.family<Map<String, dynamic>, String>((ref, phoneNumber) async {
//   try {
//     final repo = ref.read(authRepositoryProvider);
//     final result = await repo.changePhoneNumber(phoneNumber: phoneNumber);
//     return result;
//   } on SocketException {
//     return {'success': false, 'error_key': 'error.no_internet'};
//   } catch (e) {
//     return {'success': false, 'error_key': 'error.unknown'};
//   }
// });

/// ✅ Profile State Provider
final profileStateProvider =
    StateNotifierProvider<ProfileStateNotifier, ProfileState>((ref) {
  return ProfileStateNotifier();
});

class ProfileState {
  final Map<String, dynamic>? userData;
  final bool isLoading;
  final String? error;

  ProfileState({this.userData, this.isLoading = false, this.error});

  ProfileState copyWith({
    Map<String, dynamic>? userData,
    bool? isLoading,
    String? error,
  }) {
    return ProfileState(
      userData: userData ?? this.userData,
      isLoading: isLoading ?? this.isLoading,
      error: error ?? this.error,
    );
  }
}

class ProfileStateNotifier extends StateNotifier<ProfileState> {
  ProfileStateNotifier() : super(ProfileState());

  void updateUserData(Map<String, dynamic> userData) {
    state = state.copyWith(userData: userData, error: null);
  }

  void setLoading(bool isLoading) {
    state = state.copyWith(isLoading: isLoading);
  }

  void setError(String error) {
    state = state.copyWith(error: error);
  }

  void clearError() {
    state = state.copyWith(error: null);
  }
}
