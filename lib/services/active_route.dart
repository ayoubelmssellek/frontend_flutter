/// Remembers the screen the user is looking at.
///
/// A notification or deep link for that same screen must not push another
/// copy, or Back has to walk through every tap.
class ActiveRoute {
  ActiveRoute._();

  static final List<String> _stack = <String>[];
  static String? _opening;

  static String serviceRequestChat(int id) => 'service_request_chat:$id';
  static String serviceRequestOffers(int id) => 'service_request_offers:$id';
  static String orderChat(int id) => 'order_chat:$id';
  static String orderTracking(int id) => 'order_tracking:$id';
  static String orderDetails(int id) => 'order_details:$id';
  static const String notifications = 'notifications';
  static const String profile = 'profile';
  static const String clientOrders = 'client_orders';
  static const String clientChats = 'client_chats';

  static String store({
    required int storeId,
    String? productId,
    String? packId,
    bool offers = false,
  }) {
    final product = (productId ?? '').trim();
    final pack = (packId ?? '').trim();
    return 'store:$storeId:$product:$pack:${offers ? 1 : 0}';
  }

  static String reel(int? reelId) => 'reel:${reelId ?? 'feed'}';

  /// True when this tap should push. A second copy of a screen already
  /// open (even under a sheet) is false, so Back does not replay it.
  static bool tryOpen(String id) {
    if (_stack.contains(id) || _opening == id) return false;
    _opening = id;
    return true;
  }

  static void cancelOpen(String id) {
    if (_opening == id) _opening = null;
  }

  static void enter(String id) {
    if (_opening == id) _opening = null;
    _stack.add(id);
  }

  static void leave(String id) {
    final index = _stack.lastIndexOf(id);
    if (index >= 0) _stack.removeAt(index);
  }
}
