import 'package:food_app/models/client_order_model.dart' as client;
import 'package:food_app/models/order_model.dart' as driver;
import 'package:food_app/models/service_request_model.dart';

/// Inbox rules aligned with DoorDash-style active-order chat:
/// - Show only while the job is live
/// - Keep delivered (awaiting client confirm); hide completed / cancelled
/// - If never finished, auto-close after [activeMaxAge]
class ChatInboxRules {
  ChatInboxRules._();

  static const Duration activeMaxAge = Duration(hours: 24);

  /// Missing clock → treat as closed (never keep a thread forever).
  static bool _withinActiveWindow(DateTime? start) {
    if (start == null) return false;
    final age = DateTime.now().toUtc().difference(start.toUtc());
    return age < activeMaxAge;
  }

  static DateTime? _parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  /// Grocery order (client model) — inbox row.
  static bool clientOrderInInbox(client.ClientOrder order) {
    if (order.status != client.OrderStatus.accepted) return false;
    return _withinActiveWindow(order.acceptedDate ?? order.createdAt);
  }

  /// Grocery order (driver model) — inbox row.
  static bool driverOrderInInbox(driver.Order order) {
    if (order.status != driver.OrderStatus.accepted) return false;
    return _withinActiveWindow(order.acceptedDate ?? order.createdAt);
  }

  /// True when client/driver may still send messages on an order.
  static bool orderChatOpen({
    required String status,
    DateTime? acceptedAt,
    DateTime? createdAt,
  }) {
    final s = status.toLowerCase().trim();
    if (s != 'accepted') return false;
    return _withinActiveWindow(acceptedAt ?? createdAt);
  }

  /// Service request — inbox row (waiting + live negotiation/delivery + await confirm).
  static bool serviceRequestInInbox(ServiceRequestModel r) {
    if (r.isCancelled || r.isCompleted) return false;

    // Do NOT use updatedAt — message traffic would reset the 24h window.
    if (r.isOpen) {
      final created = _parse(r.createdAt);
      // Fresh create payloads can omit created_at briefly — still show in inbox.
      if (created == null) return true;
      return _withinActiveWindow(created);
    }
    if (r.isClaimed || r.isQuoted) {
      return _withinActiveWindow(
        _parse(r.claimedAt) ?? _parse(r.createdAt),
      );
    }
    if (r.isAccepted) {
      return _withinActiveWindow(
        _parse(r.acceptedAt) ?? _parse(r.createdAt),
      );
    }
    if (r.isDelivered) {
      // Awaiting client confirm — keep reachable (not history-only).
      final start =
          _parse(r.deliveredAt) ?? _parse(r.acceptedAt) ?? _parse(r.createdAt);
      if (start == null) return true;
      final age = DateTime.now().toUtc().difference(start.toUtc());
      return age < const Duration(hours: 48);
    }
    return false;
  }

  /// Free-text chat after claim / quote / accept — same 24h + terminal rules.
  /// Closed once delivered (client confirms via action bar, not free chat).
  static bool serviceRequestChatOpen(ServiceRequestModel r) {
    if (r.isCancelled || r.isCompleted || r.isDelivered) return false;
    if (r.isClaimed || r.isQuoted) {
      return _withinActiveWindow(
        _parse(r.claimedAt) ?? _parse(r.createdAt),
      );
    }
    if (r.isAccepted) {
      return _withinActiveWindow(
        _parse(r.acceptedAt) ?? _parse(r.createdAt),
      );
    }
    return false;
  }
}
