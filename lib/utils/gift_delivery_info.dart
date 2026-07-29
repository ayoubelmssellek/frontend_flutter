/// Deliver-to-someone-else info (not always a gift).
class GiftDeliveryInfo {
  const GiftDeliveryInfo({
    required this.isGift,
    this.senderName,
    this.recipientName,
    this.recipientPhone,
    this.recipientAddress,
    this.addressNotes,
  });

  /// True when order/request is for someone else (legacy field name: is_gift).
  final bool isGift;
  final String? senderName;
  final String? recipientName;
  final String? recipientPhone;
  final String? recipientAddress;

  /// Non-party leftover from [location_notes] (building tips, etc.).
  final String? addressNotes;

  bool get hasRecipient =>
      (recipientName != null && recipientName!.trim().isNotEmpty) ||
      (recipientPhone != null && recipientPhone!.trim().isNotEmpty);

  static bool _truthy(dynamic v) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    final s = v?.toString().toLowerCase().trim();
    return s == '1' || s == 'true' || s == 'yes';
  }

  static String? _clean(dynamic v) {
    final s = v?.toString().trim();
    if (s == null || s.isEmpty || s.toLowerCase() == 'null') return null;
    return s;
  }

  /// Prefer structured API fields; fall back to parsing legacy note lines.
  factory GiftDeliveryInfo.fromPayload({
    Map<String, dynamic>? json,
    bool? isGift,
    String? recipientName,
    String? recipientPhone,
    String? locationNotes,
    String? senderName,
    String? recipientAddress,
  }) {
    final map = json ?? const <String, dynamic>{};
    var gift = isGift ?? _truthy(map['is_gift'] ?? map['isGift']);
    var name = _clean(recipientName) ??
        _clean(map['recipient_name'] ?? map['recipientName']);
    var phone = _clean(recipientPhone) ??
        _clean(map['recipient_phone'] ?? map['recipientPhone']);
    final notes = _clean(locationNotes) ??
        _clean(map['location_notes'] ?? map['locationNotes']);
    final sender = _clean(senderName) ??
        _clean(map['client_name'] ?? map['clientName']) ??
        _clean((map['client'] is Map) ? (map['client'] as Map)['name'] : null);
    final recipientAddr = _clean(recipientAddress) ??
        _clean(map['address'] ?? map['address_full'] ?? map['addressFull']);

    final leftover = <String>[];
    if (notes != null) {
      for (final rawLine in notes.split(RegExp(r'[\r\n]+'))) {
        final line = rawLine.trim();
        if (line.isEmpty) continue;
        final lower = line.toLowerCase();
        if (lower.startsWith('gift / deliver to:') ||
            lower.startsWith('gift/deliver to:') ||
            lower == 'gift / deliver to someone else' ||
            lower.startsWith('deliver to:')) {
          gift = true;
          final idx = line.indexOf(':');
          if (idx >= 0) {
            final parsed = line.substring(idx + 1).trim();
            if (parsed.isNotEmpty &&
                parsed.toLowerCase() != 'someone else' &&
                (name == null || name.isEmpty)) {
              name = parsed;
            }
          }
          continue;
        }
        if (lower.startsWith('recipient phone:')) {
          gift = true;
          final idx = line.indexOf(':');
          if (idx >= 0) {
            final parsed = line.substring(idx + 1).trim();
            if (parsed.isNotEmpty && (phone == null || phone.isEmpty)) {
              phone = parsed;
            }
          }
          continue;
        }
        leftover.add(line);
      }
    }

    if (!gift && name == null && phone == null) {
      return GiftDeliveryInfo(
        isGift: false,
        senderName: sender,
        recipientAddress: recipientAddr,
        addressNotes: leftover.isEmpty ? notes : leftover.join('\n'),
      );
    }

    return GiftDeliveryInfo(
      isGift: gift || name != null || phone != null,
      senderName: sender,
      recipientName: name,
      recipientPhone: phone,
      recipientAddress: recipientAddr,
      addressNotes: leftover.isEmpty ? null : leftover.join('\n'),
    );
  }
}
