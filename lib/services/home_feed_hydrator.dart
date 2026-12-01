import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/notifications_providers.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/providers/promotional_banners_provider/promotional_banners_providers.dart';
import 'package:food_app/providers/rating_providers.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/repositories/home_repository.dart';
import 'package:food_app/services/feature_flags_service.dart';
import 'package:food_app/services/home_snap_cache.dart';

final homeRepositoryProvider = Provider((ref) => HomeRepository());

class HomeBffLoadResult {
  const HomeBffLoadResult({
    required this.success,
    this.me,
  });

  final bool success;
  final Map<String, dynamic>? me;
}

List<ClientOrder> _parseOrders(dynamic raw) {
  if (raw is! List) return const [];
  final orders = <ClientOrder>[];
  for (final item in raw) {
    try {
      if (item is Map<String, dynamic>) {
        orders.add(ClientOrder.fromJson(item));
      } else if (item is Map) {
        orders.add(ClientOrder.fromJson(Map<String, dynamic>.from(item)));
      }
    } catch (_) {}
  }
  return orders;
}

List<ServiceRequestModel> _parseServiceRequests(dynamic raw) {
  if (raw is! List) return const [];
  final items = <ServiceRequestModel>[];
  for (final e in raw) {
    if (e is! Map) continue;
    try {
      items.add(ServiceRequestModel.fromJson(Map<String, dynamic>.from(e)));
    } catch (_) {}
  }
  return items.where(ChatInboxRules.serviceRequestInInbox).toList();
}

int _parseUnreadCount(dynamic raw) {
  if (raw is! Map) return 0;
  return int.tryParse('${raw['unread_count']}') ?? 0;
}

/// Apply GET /home payload into existing home providers (same shapes as individual APIs).
/// Returns `me` map when present so the caller can update [clientHomeStateProvider].
Future<Map<String, dynamic>?> hydrateHomeFromBff(
  WidgetRef ref, {
  required Map<String, dynamic> data,
  required String languageCode,
}) async {
  final lang = languageCode.isEmpty ? 'ar' : languageCode;
  FeatureFlagsService.instance.applyFromHome(data);
  final types = data['business_types'];
  final banners = data['banners'];

  HomeSnapCache.suppressBackgroundRefresh = true;
  try {
    if (types is List) {
      await HomeSnapCache.writeJson(HomeSnapCache.businessTypesKey, types);
    }
    if (banners != null) {
      // Match promotionalBannersRepository shape: whole API body under provider data.
      await HomeSnapCache.writeJson(
        HomeSnapCache.bannersKey(lang),
        {'success': true, 'data': banners},
      );
    }

    ref.invalidate(businessTypesProvider);
    ref.invalidate(promotionalBannersProvider(lang));
    await Future.wait([
      ref.read(businessTypesProvider.future),
      ref.read(promotionalBannersProvider(lang).future),
    ]);
  } finally {
    HomeSnapCache.suppressBackgroundRefresh = false;
  }

  final activeOrders = _parseOrders(data['active_orders']);
  ref.read(activeClientOrdersProvider.notifier).applyFromHome(activeOrders);

  // orders history is deferred until ClientOrdersPage opens (not part of /home).

  final srs = _parseServiceRequests(data['service_requests']);
  await ref.read(clientServiceRequestsProvider.notifier).applyFromHome(srs);

  final lastOrder = data['last_order'];
  if (lastOrder != null) {
    ref.read(homeLastOrderSeedProvider.notifier).state = {
      'success': true,
      'data': lastOrder is Map
          ? Map<String, dynamic>.from(lastOrder)
          : lastOrder,
      'message_key': 'rating.success.last_order_fetched',
    };
    ref.invalidate(lastOrderForRatingProvider);
  }

  final notifications = data['notifications'];
  if (notifications != null) {
    // /home only sends unread_count for the bell badge; list loads on open.
    await ref
        .read(notificationsProvider.notifier)
        .applyUnreadCountFromHome(_parseUnreadCount(notifications));
  }

  final me = data['me'];
  if (me is Map) {
    return Map<String, dynamic>.from(me);
  }
  return null;
}

/// Fetch GET /home and hydrate providers. Returns success + optional me payload.
Future<HomeBffLoadResult> loadHomeViaBff(
  WidgetRef ref, {
  required String languageCode,
}) async {
  final result = await ref.read(homeRepositoryProvider).getHome(
        languageCode: languageCode,
      );
  if (result['success'] != true || result['data'] is! Map) {
    return const HomeBffLoadResult(success: false);
  }
  final me = await hydrateHomeFromBff(
    ref,
    data: Map<String, dynamic>.from(result['data'] as Map),
    languageCode: languageCode,
  );
  return HomeBffLoadResult(success: true, me: me);
}
