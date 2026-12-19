class ServiceRequestHandlingLabel {
  final int id;
  final String title;
  final String titleAr;
  final String titleEn;
  final String titleFr;
  final double fee;

  const ServiceRequestHandlingLabel({
    required this.id,
    required this.title,
    this.titleAr = '',
    this.titleEn = '',
    this.titleFr = '',
    this.fee = 0,
  });

  factory ServiceRequestHandlingLabel.fromJson(Map<String, dynamic> json) {
    return ServiceRequestHandlingLabel(
      id: int.tryParse('${json['id']}') ?? 0,
      title: (json['title'] ?? '').toString(),
      titleAr: (json['title_ar'] ?? '').toString(),
      titleEn: (json['title_en'] ?? '').toString(),
      titleFr: (json['title_fr'] ?? '').toString(),
      fee: _toDouble(json['fee']) ?? 0,
    );
  }

  String localizedTitle(String languageCode) {
    final code = languageCode.toLowerCase();
    String pick(String value) => value.trim();
    if (code.startsWith('fr') && pick(titleFr).isNotEmpty) return pick(titleFr);
    if (code.startsWith('en') && pick(titleEn).isNotEmpty) return pick(titleEn);
    if (code.startsWith('ar') && pick(titleAr).isNotEmpty) return pick(titleAr);
    if (pick(title).isNotEmpty) return pick(title);
    if (pick(titleAr).isNotEmpty) return pick(titleAr);
    if (pick(titleEn).isNotEmpty) return pick(titleEn);
    return pick(titleFr);
  }
}

double? _toDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

double _toDoubleOrZero(dynamic value) => _toDouble(value) ?? 0;

class ServiceRequestQuote {
  final int id;
  final int? driverId;
  /// Who sent this pending/accepted offer: `driver` or `client`.
  final String proposedBy;
  final double itemsAmount;
  final double deliveryFee;
  final double serviceFee;
  final double total;
  final String? message;
  final String status;
  final String? createdAt;
  final ServiceRequestParty? driver;

  const ServiceRequestQuote({
    required this.id,
    this.driverId,
    this.proposedBy = 'driver',
    required this.itemsAmount,
    required this.deliveryFee,
    required this.serviceFee,
    required this.total,
    this.message,
    required this.status,
    this.createdAt,
    this.driver,
  });

  bool get isProposedByDriver => proposedBy == 'driver';
  bool get isProposedByClient => proposedBy == 'client';
  bool get isPending => status.toLowerCase() == 'pending';

  factory ServiceRequestQuote.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? asMap(dynamic v) {
      if (v is Map<String, dynamic>) return v;
      if (v is Map) return Map<String, dynamic>.from(v);
      return null;
    }

    final driverMap = asMap(json['driver']);
    return ServiceRequestQuote(
      id: int.tryParse('${json['id']}') ?? 0,
      driverId: int.tryParse('${json['driver_id'] ?? driverMap?['id'] ?? ''}'),
      proposedBy: json['proposed_by']?.toString() ?? 'driver',
      itemsAmount: _toDoubleOrZero(json['items_amount']),
      deliveryFee: _toDoubleOrZero(json['delivery_fee']),
      serviceFee: _toDoubleOrZero(json['service_fee']),
      total: _toDoubleOrZero(json['total']),
      message: json['message']?.toString(),
      status: json['status']?.toString() ?? 'pending',
      createdAt: json['created_at']?.toString(),
      driver: driverMap != null ? ServiceRequestParty.fromJson(driverMap) : null,
    );
  }
}

class ServiceRequestMessage {
  final int id;
  final String type;
  final String body;
  final String senderRole;
  final int? senderUserId;
  final Map<String, dynamic>? meta;
  final bool wasRedacted;
  final String? createdAt;

  /// Service request or order this row belongs to. Missing on older saved rows.
  final int? threadId;

  /// WhatsApp-style local delivery state for outbound messages.
  /// `sent` = confirmed by server (or inbound/system).
  final String localStatus; // pending | sending | sent | failed

  /// Stable client UUID for offline queue + server idempotency.
  final String? clientMsgId;

  const ServiceRequestMessage({
    required this.id,
    required this.type,
    required this.body,
    required this.senderRole,
    this.senderUserId,
    this.meta,
    this.wasRedacted = false,
    this.createdAt,
    this.threadId,
    this.localStatus = 'sent',
    this.clientMsgId,
  });

  bool get isPending =>
      localStatus == 'pending' || localStatus == 'sending';
  bool get isFailed => localStatus == 'failed';
  bool get isLocalOnly => id < 0 || isPending || isFailed;

  /// A row the chat can show. Unknown or empty children never become a bubble.
  bool get isWellFormedChatRow {
    const types = {
      'text',
      'image',
      'system',
      'status',
      'price_offer',
      'quote_accepted',
      'quote_denied',
    };
    if (!types.contains(type)) return false;
    const roles = {'client', 'driver', 'system'};
    if (!roles.contains(senderRole)) return false;
    if ((type == 'text' || type == 'image') && body.trim().isEmpty) return false;
    return true;
  }

  /// True when this row is part of [threadId]. A reused request number, another
  /// order, or a realtime child from an older room does not pass.
  bool belongsInThread({required int threadId, DateTime? openedAt}) {
    if (!isWellFormedChatRow) return false;
    final bound = this.threadId;
    if (bound != null && bound > 0 && bound != threadId) return false;
    if (openedAt != null) {
      final at = DateTime.tryParse(createdAt ?? '')?.toUtc();
      if (at != null &&
          at.isBefore(openedAt.toUtc().subtract(const Duration(minutes: 2)))) {
        return false;
      }
    }
    return true;
  }

  String? get resolvedClientMsgId {
    if (clientMsgId != null && clientMsgId!.isNotEmpty) return clientMsgId;
    final fromMeta = meta?['client_msg_id']?.toString();
    if (fromMeta != null && fromMeta.isNotEmpty) return fromMeta;
    return null;
  }

  ServiceRequestMessage copyWith({
    int? id,
    String? type,
    String? body,
    String? senderRole,
    int? senderUserId,
    Map<String, dynamic>? meta,
    bool? wasRedacted,
    String? createdAt,
    int? threadId,
    String? localStatus,
    String? clientMsgId,
  }) {
    return ServiceRequestMessage(
      id: id ?? this.id,
      type: type ?? this.type,
      body: body ?? this.body,
      senderRole: senderRole ?? this.senderRole,
      senderUserId: senderUserId ?? this.senderUserId,
      meta: meta ?? this.meta,
      wasRedacted: wasRedacted ?? this.wasRedacted,
      createdAt: createdAt ?? this.createdAt,
      threadId: threadId ?? this.threadId,
      localStatus: localStatus ?? this.localStatus,
      clientMsgId: clientMsgId ?? this.clientMsgId,
    );
  }

  factory ServiceRequestMessage.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? meta;
    final rawMeta = json['meta'] ?? json['Meta'];
    if (rawMeta is Map) {
      meta = Map<String, dynamic>.from(rawMeta);
    }

    final clientMsgId = (json['client_msg_id'] ??
            json['clientMsgId'] ??
            meta?['client_msg_id'])
        ?.toString();

    final threadRaw = json['thread_id'] ??
        json['service_request_id'] ??
        json['serviceRequestId'] ??
        json['order_id'] ??
        json['orderId'];

    return ServiceRequestMessage(
      id: int.tryParse('${json['id']}') ?? 0,
      type: (json['type'] ?? 'text').toString(),
      body: (json['body'] ?? '').toString(),
      senderRole:
          (json['sender_role'] ?? json['senderRole'] ?? 'system').toString(),
      senderUserId: json['sender_user_id'] != null || json['senderUserId'] != null
          ? int.tryParse('${json['sender_user_id'] ?? json['senderUserId']}')
          : null,
      meta: meta,
      wasRedacted: json['was_redacted'] == true || json['wasRedacted'] == true,
      createdAt: (json['created_at'] ?? json['createdAt'])?.toString(),
      threadId: int.tryParse('${threadRaw ?? ''}'),
      localStatus: (json['local_status'] ?? json['localStatus'] ?? 'sent')
          .toString(),
      clientMsgId: clientMsgId,
    );
  }

  Map<String, dynamic> toLocalJson() {
    return {
      'id': id,
      'type': type,
      'body': body,
      'sender_role': senderRole,
      'sender_user_id': senderUserId,
      'meta': meta,
      'was_redacted': wasRedacted,
      'created_at': createdAt,
      'thread_id': threadId,
      'local_status': localStatus,
      'client_msg_id': clientMsgId,
    };
  }
}

class ServiceRequestParty {
  final int id;
  final String? name;
  final double? avgRating;
  final String? avatar;
  /// Finished store orders plus finished service requests.
  final int deliveriesCount;
  /// Visible to the driver only after the quote is accepted.
  final String? phone;

  const ServiceRequestParty({
    required this.id,
    this.name,
    this.avgRating,
    this.avatar,
    this.deliveriesCount = 0,
    this.phone,
  });

  factory ServiceRequestParty.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const ServiceRequestParty(id: 0);
    }
    return ServiceRequestParty(
      id: int.tryParse('${json['id']}') ?? 0,
      name: json['name']?.toString(),
      avgRating: _toDouble(json['avg_rating']),
      avatar: json['avatar']?.toString(),
      deliveriesCount: int.tryParse('${json['deliveries_count'] ?? 0}') ?? 0,
      phone: json['phone']?.toString(),
    );
  }
}

class ServiceRequestModel {
  final int id;
  final String publicId;
  final String description;
  final List<ServiceRequestHandlingLabel> handlingLabels;
  /// Price the client pays for the service. Delivery fee is added on top.
  final double? clientOfferAmount;
  final double? deliveryFee;
  final double? serviceFee;
  final double handlingFee;
  final String status;
  final List<String> photos;
  /// Structured shopping list for weighable / no-price requests.
  final List<Map<String, dynamic>> items;
  final double? latitude;
  final double? longitude;
  final String? addressApprox;
  final String? addressFull;
  final String? buildingName;
  final String? floor;
  final String? locationNotes;
  /// From / pickup pin (trip start).
  final double? pickupLatitude;
  final double? pickupLongitude;
  final String? pickupAddressApprox;
  final String? pickupAddressFull;
  final String? pickupBuildingName;
  final String? pickupFloor;
  final String? pickupLocationNotes;
  final bool isGift;
  final String? recipientName;
  final String? recipientPhone;
  final String? chatRoomId;
  final bool chatAvailable;
  final String? safetyNotice;
  final double? distanceKm;
  final ServiceRequestQuote? activeQuote;
  final ServiceRequestQuote? acceptedQuote;
  final List<ServiceRequestQuote> pendingQuotes;
  final bool biddingOpen;
  final ServiceRequestParty? client;
  final ServiceRequestParty? driver;
  final String? claimedAt;
  final String? acceptedAt;
  final String? deliveredAt;
  final String? createdAt;
  final String? updatedAt;
  final String? expiresAt;

  const ServiceRequestModel({
    required this.id,
    required this.publicId,
    required this.description,
    this.handlingLabels = const [],
    this.clientOfferAmount,
    this.deliveryFee,
    this.serviceFee,
    this.handlingFee = 0,
    required this.status,
    this.photos = const [],
    this.items = const [],
    this.latitude,
    this.longitude,
    this.addressApprox,
    this.addressFull,
    this.buildingName,
    this.floor,
    this.locationNotes,
    this.pickupLatitude,
    this.pickupLongitude,
    this.pickupAddressApprox,
    this.pickupAddressFull,
    this.pickupBuildingName,
    this.pickupFloor,
    this.pickupLocationNotes,
    this.isGift = false,
    this.recipientName,
    this.recipientPhone,
    this.chatRoomId,
    this.chatAvailable = false,
    this.safetyNotice,
    this.distanceKm,
    this.activeQuote,
    this.acceptedQuote,
    this.pendingQuotes = const [],
    this.biddingOpen = false,
    this.client,
    this.driver,
    this.claimedAt,
    this.acceptedAt,
    this.deliveredAt,
    this.createdAt,
    this.updatedAt,
    this.expiresAt,
  });

  String get normalizedStatus => status.toLowerCase().trim();

  /// Delivery fee plus service fee added on the service price.
  double get addedTripFees => (deliveryFee ?? 0) + (serviceFee ?? 0);

  double? get clientPayTotal {
    final service = clientOfferAmount;
    if (service == null) return null;
    return service + addedTripFees;
  }

  bool get isOpen => normalizedStatus == 'open';
  bool get isClaimed => normalizedStatus == 'claimed';
  bool get isQuoted => normalizedStatus == 'quoted';
  bool get isAccepted => normalizedStatus == 'accepted';
  bool get isDelivered => normalizedStatus == 'delivered';
  bool get isCompleted => normalizedStatus == 'completed';
  bool get isCancelled => normalizedStatus == 'cancelled';
  bool get hasShoppingItems => items.isNotEmpty;
  bool get hasPickupLocation =>
      pickupLatitude != null && pickupLongitude != null;
  bool get hasDropoffLocation => latitude != null && longitude != null;
  bool get isBiddingOpen => biddingOpen || (isOpen && driver == null);
  bool get canChat =>
      chatAvailable &&
      const {'claimed', 'quoted', 'accepted'}
          .contains(normalizedStatus);

  /// Phone the driver should call after accept: recipient (someone else) or client.
  String? get driverContactPhone {
    if (isGift) {
      final recipient = recipientPhone?.trim();
      if (recipient != null && recipient.isNotEmpty) return recipient;
    }
    final clientPhone = client?.phone?.trim();
    if (clientPhone != null && clientPhone.isNotEmpty) return clientPhone;
    return null;
  }

  String? get driverContactLabel {
    if (isGift) {
      final name = recipientName?.trim();
      if (name != null && name.isNotEmpty) return name;
      return null;
    }
    return client?.name?.trim();
  }

  factory ServiceRequestModel.fromJson(Map<String, dynamic> json) {
    final photosRaw = json['photos'];
    final photos = <String>[];
    if (photosRaw is List) {
      for (final p in photosRaw) {
        final s = p?.toString();
        if (s != null && s.isNotEmpty) photos.add(s);
      }
    }

    final items = <Map<String, dynamic>>[];
    final itemsRaw = json['items'];
    if (itemsRaw is List) {
      for (final row in itemsRaw) {
        if (row is Map) items.add(Map<String, dynamic>.from(row));
      }
    }

    Map<String, dynamic>? asMap(dynamic v) {
      if (v is Map<String, dynamic>) return v;
      if (v is Map) return Map<String, dynamic>.from(v);
      return null;
    }

    return ServiceRequestModel(
      id: int.tryParse('${json['id']}') ?? 0,
      publicId: (json['public_id'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      handlingLabels: () {
        final raw = json['handling_labels'];
        if (raw is! List) return const <ServiceRequestHandlingLabel>[];
        return raw
            .whereType<Object>()
            .map((row) => asMap(row))
            .whereType<Map<String, dynamic>>()
            .map(ServiceRequestHandlingLabel.fromJson)
            .where((label) => label.id > 0)
            .toList();
      }(),
      clientOfferAmount: _toDouble(json['client_offer_amount']),
      deliveryFee: _toDouble(json['delivery_fee']),
      serviceFee: _toDouble(json['service_fee']),
      handlingFee: _toDouble(json['handling_fee']) ?? 0,
      status: (json['status'] ?? 'open').toString().toLowerCase().trim(),
      photos: photos,
      items: items,
      latitude: _toDouble(json['latitude']),
      longitude: _toDouble(json['longitude']),
      addressApprox: json['address_approx']?.toString(),
      addressFull: json['address_full']?.toString(),
      buildingName: json['building_name']?.toString(),
      floor: json['floor']?.toString(),
      locationNotes: json['location_notes']?.toString(),
      pickupLatitude: _toDouble(json['pickup_latitude']),
      pickupLongitude: _toDouble(json['pickup_longitude']),
      pickupAddressApprox: json['pickup_address_approx']?.toString(),
      pickupAddressFull: json['pickup_address_full']?.toString(),
      pickupBuildingName: json['pickup_building_name']?.toString(),
      pickupFloor: json['pickup_floor']?.toString(),
      pickupLocationNotes: json['pickup_location_notes']?.toString(),
      isGift: json['is_gift'] == true ||
          json['is_gift'] == 1 ||
          json['is_gift']?.toString() == '1',
      recipientName: json['recipient_name']?.toString(),
      recipientPhone: json['recipient_phone']?.toString(),
      chatRoomId: json['chat_room_id']?.toString(),
      chatAvailable: json['chat_available'] == true,
      safetyNotice: json['safety_notice']?.toString(),
      distanceKm: _toDouble(json['distance_km']),
      activeQuote: asMap(json['active_quote']) != null
          ? ServiceRequestQuote.fromJson(asMap(json['active_quote'])!)
          : null,
      acceptedQuote: asMap(json['accepted_quote']) != null
          ? ServiceRequestQuote.fromJson(asMap(json['accepted_quote'])!)
          : null,
      pendingQuotes: () {
        final raw = json['pending_quotes'];
        if (raw is! List) return const <ServiceRequestQuote>[];
        return raw
            .whereType<Object>()
            .map((row) => asMap(row))
            .whereType<Map<String, dynamic>>()
            .map(ServiceRequestQuote.fromJson)
            .toList();
      }(),
      biddingOpen: json['bidding_open'] == true ||
          json['bidding_open'] == 1 ||
          json['bidding_open']?.toString() == '1',
      client: ServiceRequestParty.fromJson(asMap(json['client'])),
      driver: ServiceRequestParty.fromJson(asMap(json['driver'])),
      claimedAt: json['claimed_at']?.toString(),
      acceptedAt: json['accepted_at']?.toString(),
      deliveredAt: json['delivered_at']?.toString(),
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
      expiresAt: json['expires_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'public_id': publicId,
        'description': description,
        'handling_labels': handlingLabels
            .map(
              (label) => {
                'id': label.id,
                'title': label.title,
                'title_ar': label.titleAr,
                'title_en': label.titleEn,
                'title_fr': label.titleFr,
                'fee': label.fee,
              },
            )
            .toList(),
        'status': status,
        'photos': photos,
        'items': items,
        'latitude': latitude,
        'longitude': longitude,
        'address_approx': addressApprox,
        'address_full': addressFull,
        'building_name': buildingName,
        'floor': floor,
        'location_notes': locationNotes,
        'pickup_latitude': pickupLatitude,
        'pickup_longitude': pickupLongitude,
        'pickup_address_approx': pickupAddressApprox,
        'pickup_address_full': pickupAddressFull,
        'pickup_building_name': pickupBuildingName,
        'pickup_floor': pickupFloor,
        'pickup_location_notes': pickupLocationNotes,
        'is_gift': isGift,
        'recipient_name': recipientName,
        'recipient_phone': recipientPhone,
        'chat_room_id': chatRoomId,
        'chat_available': chatAvailable,
        'safety_notice': safetyNotice,
        'distance_km': distanceKm,
        'claimed_at': claimedAt,
        'client': client == null
            ? null
            : {
                'id': client!.id,
                'name': client!.name,
                'avg_rating': client!.avgRating,
                'avatar': client!.avatar,
              },
        'driver': driver == null
            ? null
            : {
                'id': driver!.id,
                'name': driver!.name,
                'avg_rating': driver!.avgRating,
                'avatar': driver!.avatar,
              },
        'created_at': createdAt,
        'updated_at': updatedAt,
        'expires_at': expiresAt,
        'accepted_at': acceptedAt,
        'delivered_at': deliveredAt,
      };
}
