import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

/// Fire-and-forget Firebase Analytics for client product insights.
/// Never await this on the UI critical path — all methods return immediately.
class AppAnalytics {
  AppAnalytics._();

  static final FirebaseAnalytics _fa = FirebaseAnalytics.instance;
  static bool _enabled = true;

  /// Observer for automatic `screen_view` on Navigator routes (optional).
  static FirebaseAnalyticsObserver get observer =>
      FirebaseAnalyticsObserver(analytics: _fa);

  static void setEnabled(bool enabled) => _enabled = enabled;

  static void _log(String name, [Map<String, Object?>? params]) {
    if (!_enabled) return;
    // Do not await — batch upload happens in the background.
    // ignore: discarded_futures
    () async {
      try {
        final cleaned = <String, Object>{};
        params?.forEach((key, value) {
          if (value == null) return;
          if (value is String) {
            final t = value.trim();
            if (t.isEmpty) return;
            // Firebase string param max ~100 chars.
            cleaned[key] = t.length > 100 ? t.substring(0, 100) : t;
          } else if (value is num || value is bool) {
            cleaned[key] = value;
          } else {
            final s = value.toString();
            if (s.isEmpty) return;
            cleaned[key] = s.length > 100 ? s.substring(0, 100) : s;
          }
        });
        await _fa.logEvent(
          name: name,
          parameters: cleaned.isEmpty ? null : cleaned,
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[AppAnalytics] $name failed: $e');
        }
      }
    }();
  }

  static void setUserRole(String role) {
    if (!_enabled) return;
    // ignore: discarded_futures
    () async {
      try {
        await _fa.setUserProperty(name: 'user_role', value: role);
      } catch (_) {}
    }();
  }

  static void logScreenView(String screenName) {
    if (!_enabled) return;
    // ignore: discarded_futures
    () async {
      try {
        await _fa.logScreenView(screenName: screenName);
      } catch (_) {}
    }();
  }

  // --- Phase 1 events ---

  static void storeView({
    required Object? shopId,
    String? shopName,
    String? businessType,
    bool? isOpen,
    String? source,
  }) {
    _log('store_view', {
      'shop_id': shopId?.toString(),
      'shop_name': shopName,
      'business_type': businessType,
      'is_open': isOpen == true ? 1 : 0,
      'source': source ?? 'unknown',
    });
  }

  static void productModalOpen({
    required Object? productId,
    Object? shopId,
    String? source,
    bool? hasOffer,
  }) {
    _log('product_modal_open', {
      'product_id': productId?.toString(),
      'shop_id': shopId?.toString(),
      'source': source ?? 'unknown',
      'has_offer': hasOffer == true ? 1 : 0,
    });
  }

  static void addToCart({
    required Object? productId,
    Object? shopId,
    int quantity = 1,
    num? price,
    String? source,
    bool isPack = false,
  }) {
    _log('add_to_cart', {
      'product_id': productId?.toString(),
      'shop_id': shopId?.toString(),
      'quantity': quantity,
      'price': price,
      'source': source ?? 'unknown',
      'is_pack': isPack ? 1 : 0,
    });
  }

  static void removeFromCart({
    Object? productId,
    Object? shopId,
  }) {
    _log('remove_from_cart', {
      'product_id': productId?.toString(),
      'shop_id': shopId?.toString(),
    });
  }

  static void searchSubmit({
    required String query,
    int productCount = 0,
    int shopCount = 0,
    String surface = 'home',
  }) {
    final hasResults = productCount + shopCount > 0;
    _log('search_submit', {
      'query': query,
      'product_count': productCount,
      'shop_count': shopCount,
      'has_results': hasResults ? 1 : 0,
      'surface': surface,
    });
    if (!hasResults) {
      _log('search_empty', {
        'query': query,
        'surface': surface,
      });
    }
  }

  static void checkoutStart({
    int itemCount = 0,
    num? cartValue,
    int shopCount = 0,
  }) {
    _log('checkout_start', {
      'item_count': itemCount,
      'cart_value': cartValue,
      'shop_count': shopCount,
    });
  }

  static void checkoutContinueToPayment({
    int itemCount = 0,
    num? cartValue,
  }) {
    _log('checkout_continue_to_payment', {
      'item_count': itemCount,
      'cart_value': cartValue,
    });
  }

  static void placeOrderTap({
    num? total,
    bool isGift = false,
    bool promoApplied = false,
  }) {
    _log('place_order_tap', {
      'total': total,
      'is_gift': isGift ? 1 : 0,
      'promo_applied': promoApplied ? 1 : 0,
    });
  }

  static void placeOrderFailed({String? reason}) {
    _log('place_order_failed', {
      'reason': reason ?? 'unknown',
    });
  }

  static void placeOrderSuccess({Object? orderId}) {
    _log('place_order_success', {
      'order_id': orderId?.toString(),
    });
  }

  /// App / Universal link opened — use to see which links bring traffic.
  static void deepLinkOpen({
    required String linkType,
    String? path,
    Object? storeId,
    Object? productId,
    Object? packId,
    String? promoCode,
    String? utmSource,
    String? utmMedium,
    String? utmCampaign,
    String? utmContent,
    String? ref,
    bool coldStart = false,
  }) {
    _log('deep_link_open', {
      'link_type': linkType,
      'path': path,
      'store_id': storeId?.toString(),
      'product_id': productId?.toString(),
      'pack_id': packId?.toString(),
      'promo_code': promoCode,
      'utm_source': utmSource,
      'utm_medium': utmMedium,
      'utm_campaign': utmCampaign,
      'utm_content': utmContent,
      'ref': ref,
      'cold_start': coldStart ? 1 : 0,
    });
  }
}
