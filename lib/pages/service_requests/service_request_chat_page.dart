import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart' as app_msg;
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/delivery/order_map_page.dart';
import 'package:food_app/pages/home/driver_tracking_map_page.dart';
import 'package:food_app/pages/service_requests/driver_request_history_page.dart';
import 'package:food_app/pages/service_requests/service_request_cancel_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/chat_unread_provider.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/services/delivery/driver_client_tracking_flow.dart';
import 'package:food_app/services/service_request_chat_controller.dart';
import 'package:food_app/services/service_request_chat_local_store.dart';
import 'package:food_app/services/tracking/service_request_tracking_ids.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_dialogs.dart';
import 'package:food_app/utils/gift_delivery_info.dart';
import 'package:food_app/utils/phone_call.dart';
import 'package:food_app/widgets/gift_delivery_banner.dart';
import 'package:food_app/widgets/home_page/driver_rating_sheet.dart';
import 'package:food_app/utils/keyboard_dismiss.dart';
import 'package:food_app/widgets/service_requests/peer_avatar.dart';
import 'package:food_app/widgets/service_requests/service_request_shopping_details.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

/// Client tracks the driver; driver navigates to the delivery (To) pin.
void openServiceRequestDeliveryMap({
  required BuildContext context,
  required ServiceRequestModel request,
  required bool isDriver,
  int? currentDriverId,
  VoidCallback? onClientOpenChat,
}) {
  final lat = request.latitude;
  final lng = request.longitude;
  if (lat == null || lng == null) return;

  final address = (request.addressFull?.trim().isNotEmpty == true)
      ? request.addressFull!.trim()
      : (request.addressApprox?.trim().isNotEmpty == true
          ? request.addressApprox!.trim()
          : srTr('to_location', 'To'));
  final trackingKey =
      ServiceRequestTrackingIds.trackingKeyFor(request.id);
  final label = request.publicId.isNotEmpty
      ? request.publicId
      : '#${request.id}';
  final title = srTr('to_location', 'To');

  if (isDriver) {
    _openDriverNavigationMap(
      context: context,
      address: address,
      title: title,
      lat: lat,
      lng: lng,
      trackingKey: trackingKey,
      driverId: currentDriverId ?? request.driver?.id,
      kind: OrderMapDestinationKind.customer,
    );
    return;
  }

  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DriverTrackingMapPage(
        orderId: trackingKey,
        orderLabel: label,
        expectedDriverId: request.driver?.id,
        driverName: request.driver?.name,
        driverAvatar: request.driver?.avatar,
        destinationLabel: title,
        destinationAddress: address,
        destinationLat: lat,
        destinationLng: lng,
        onOpenChat: onClientOpenChat ?? () => Navigator.of(context).pop(),
      ),
    ),
  );
}

/// Driver navigates to the From (pickup) pin.
void openServiceRequestPickupMap({
  required BuildContext context,
  required ServiceRequestModel request,
  int? currentDriverId,
}) {
  final lat = request.pickupLatitude;
  final lng = request.pickupLongitude;
  if (lat == null || lng == null) return;

  final address = (request.pickupAddressFull?.trim().isNotEmpty == true)
      ? request.pickupAddressFull!.trim()
      : (request.pickupAddressApprox?.trim().isNotEmpty == true
          ? request.pickupAddressApprox!.trim()
          : srTr('from_location', 'From'));
  final trackingKey =
      ServiceRequestTrackingIds.trackingKeyFor(request.id);
  final title = srTr('from_location', 'From');

  _openDriverNavigationMap(
    context: context,
    address: address,
    title: title,
    lat: lat,
    lng: lng,
    trackingKey: trackingKey,
    driverId: currentDriverId ?? request.driver?.id,
    kind: OrderMapDestinationKind.customer,
  );
}

/// Driver face: route from the driver's GPS to the pin, with turn-by-turn.
/// The client keeps [DriverTrackingMapPage] (watch the driver).
/// [OrderMapDestinationKind.customer] also keeps publishing this driver's
/// location on the service-request tracking key so the client map stays live.
void _openDriverNavigationMap({
  required BuildContext context,
  required String address,
  required String title,
  required double lat,
  required double lng,
  required int trackingKey,
  required int? driverId,
  required OrderMapDestinationKind kind,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => OrderMapPage(
        address: address,
        title: title,
        latitude: lat,
        longitude: lng,
        orderId: trackingKey,
        driverId: driverId,
        destinationKind: kind,
      ),
    ),
  );
}

/// WhatsApp-style request chat — opens instantly, no blocking loader.
class ServiceRequestChatPage extends ConsumerStatefulWidget {
  const ServiceRequestChatPage({
    super.key,
    required this.requestId,
    required this.isDriver,
    this.initialRequest,
  });

  final int requestId;
  final bool isDriver;
  final ServiceRequestModel? initialRequest;

  @override
  ConsumerState<ServiceRequestChatPage> createState() =>
      _ServiceRequestChatPageState();
}

class _ServiceRequestChatPageState extends ConsumerState<ServiceRequestChatPage> {
  static const _chatBg = Color(0xFFE8E2D6);
  static const _bubbleMine = Color(0xFFD9FDD3);
  static const _bubbleTheirs = Color(0xFFFFFFFF);

  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  late final ServiceRequestChatController _chat;

  ServiceRequestModel? _request;
  List<ServiceRequestMessage> _messages = const [];
  bool _acting = false;
  bool _composerEnabled = true;
  /// Only auto-scroll when the user is already near the latest message.
  bool _stickToBottom = true;
  /// Room currently attached — must update when room changes (not initialRequest).
  String? _activeChatRoomId;
  StreamSubscription<List<ServiceRequestMessage>>? _messagesSub;
  StreamSubscription<String>? _requestSyncSub;
  Timer? _requestSyncDebounce;
  bool _requestRefreshInFlight = false;
  bool _requestRefreshQueued = false;
  bool _driverLiveTrackingKicked = false;

  @override
  void initState() {
    super.initState();
    _chat = ServiceRequestChatController();
    _request = widget.initialRequest;
    _composerEnabled = _canCompose(_request);
    _scrollController.addListener(_onScrollPositionChanged);

    // Opening this thread clears the Chats-tab red dot for it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        ref.read(chatUnreadProvider.notifier).clearServiceRequest(widget.requestId),
      );
    });

    // Instant paint from memory before first frame (WhatsApp msgstore).
    final peeked = ServiceRequestChatLocalStore.instance
        .peekMessages(widget.requestId);
    if (peeked != null && peeked.isNotEmpty) {
      _messages = [
        for (final m in peeked)
          if (_showMessage(m)) m,
      ];
    }

    _messagesSub = _chat.messagesStream.listen((msgs) {
      if (!mounted) return;
      final painted = [
        for (final m in msgs)
          if (_showMessage(m)) m,
      ];
      final jump = _messages.isEmpty && painted.isNotEmpty;
      final prevLen = _messages.length;
      setState(() => _messages = painted);
      final grew = painted.length > prevLen;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
        // Never yank the user back down while they are reading history.
        if (!jump && !_stickToBottom) return;
        if (jump) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        } else if (grew || _stickToBottom) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    });

    // Offer / delivered / confirm: refresh request chrome live (no reopen).
    _requestSyncSub = _chat.requestSyncStream.listen((reason) {
      if (!mounted) return;
      _requestSyncDebounce?.cancel();
      _requestSyncDebounce = Timer(const Duration(milliseconds: 250), () {
        if (!mounted) return;
        unawaited(_refreshRequestInBackground());
      });
    });

    _activeChatRoomId =
        _request?.chatRoomId?.trim().isNotEmpty == true
            ? _request!.chatRoomId!.trim()
            : 'request_${widget.requestId}';
    _chat.start(
      widget.requestId,
      chatRoomId: _activeChatRoomId,
      openedAt: DateTime.tryParse(_request?.createdAt ?? ''),
    );
    _refreshRequestInBackground();
  }

  void _onScrollPositionChanged() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    // Within ~120px of the bottom → keep following new messages.
    _stickToBottom = pos.maxScrollExtent - pos.pixels <= 120;
  }

  /// Free chat only after both sides accept a price, while still active.
  bool _canCompose(ServiceRequestModel? req) {
    if (req == null) return false;
    if (req.status != 'accepted') return false;
    return ChatInboxRules.serviceRequestChatOpen(req);
  }

  /// First frame uses the same rule as the controller: only this request.
  bool _showMessage(ServiceRequestMessage m) {
    return m.belongsInThread(
      threadId: widget.requestId,
      openedAt: DateTime.tryParse(_request?.createdAt ?? ''),
    );
  }

  bool _isNegotiating(ServiceRequestModel? req) {
    if (req == null) return false;
    return req.isClaimed || req.isQuoted;
  }

  Future<void> _refreshRequestInBackground() async {
    if (_requestRefreshInFlight) {
      _requestRefreshQueued = true;
      return;
    }
    _requestRefreshInFlight = true;
    try {
      do {
        _requestRefreshQueued = false;
        final repo = ref.read(serviceRequestRepositoryProvider);
        final show = await repo.show(widget.requestId);
        if (!mounted) return;
        if (show['success'] == true && show['request'] is ServiceRequestModel) {
          final next = show['request'] as ServiceRequestModel;
          final statusChanged = next.status != _request?.status;
          final quoteChanged =
              next.activeQuote?.id != _request?.activeQuote?.id ||
              next.acceptedQuote?.id != _request?.acceptedQuote?.id;
          setState(() {
            _request = next;
            _composerEnabled = _canCompose(next);
            _messages = [
              for (final m in _messages)
                if (_showMessage(m)) m,
            ];
          });
          final openedAt = DateTime.tryParse(next.createdAt ?? '');
          if (openedAt != null) {
            _chat.noteOpenedAt(openedAt);
          }
          // Only re-attach when room actually changes. Comparing to
          // widget.initialRequest caused an infinite start loop because that
          // prop never updates after open.
          final room = next.chatRoomId?.trim();
          if (room != null &&
              room.isNotEmpty &&
              room != _activeChatRoomId) {
            _activeChatRoomId = room;
            _chat.start(
              widget.requestId,
              chatRoomId: room,
              openedAt: DateTime.tryParse(next.createdAt ?? ''),
            );
          }
          // Keep chats list in sync when peer updates status.
          if (statusChanged || quoteChanged) {
            if (widget.isDriver) {
              unawaited(
                ref.read(driverServiceRequestsProvider.notifier).load(),
              );
            } else {
              unawaited(
                ref.read(clientServiceRequestsProvider.notifier).load(),
              );
            }
          }
          _maybeKickDriverLiveTracking(next);
        }
      } while (_requestRefreshQueued && mounted);
    } finally {
      _requestRefreshInFlight = false;
    }
  }

  Future<void> _refreshRequest() async {
    await _refreshRequestInBackground();
  }

  void _maybeKickDriverLiveTracking(ServiceRequestModel req) {
    if (!widget.isDriver || !req.isAccepted || _driverLiveTrackingKicked) {
      return;
    }
    final driverId =
        ref.read(currentDeliveryManIdProvider) ?? req.driver?.id;
    if (driverId == null || driverId <= 0) return;
    _driverLiveTrackingKicked = true;
    DriverClientTrackingFlow.onDeliveryActionAfterFrame(
      context,
      ref: ref,
      orderId: ServiceRequestTrackingIds.trackingKeyFor(req.id),
      driverId: driverId,
    );
  }

  Future<void> _send() async {
    final text = _textController.text.trim();
    if (text.isEmpty || !_composerEnabled) return;

    final status = _request?.status;
    if (_shouldBlockPriceInChat(status) && _containsPriceNegotiation(text)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            srTr(
              'price_only_via_offer',
              'Use Send offer for the price. Chat is for task details only.',
            ),
          ),
        ),
      );
      return;
    }

    _textController.clear();
    _stickToBottom = true;

    // Offline-first: always keeps a local bubble; flushes when online.
    await _chat.send(
      widget.requestId,
      text,
      senderRole: widget.isDriver ? 'driver' : 'client',
    );
  }

  Future<void> _attachPhoto() async {
    if (!_composerEnabled || _acting) return;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(srTr('photo_camera', 'Camera')),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(_pickAndSendPhoto(ImageSource.camera));
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(srTr('photo_gallery', 'Gallery')),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(_pickAndSendPhoto(ImageSource.gallery));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendPhoto(ImageSource source) async {
    if (!_composerEnabled) return;
    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (image == null || !mounted) return;

      final caption = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => _PhotoCaptionPage(filePath: image.path),
        ),
      );
      if (caption == null || !mounted) return;

      if (_shouldBlockPriceInChat(_request?.status) &&
          _containsPriceNegotiation(caption)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              srTr(
                'price_only_via_offer',
                'Use Send offer for the price. Chat is for task details only.',
              ),
            ),
          ),
        );
        return;
      }

      setState(() => _acting = true);
      final uploaded = await ref
          .read(serviceRequestRepositoryProvider)
          .uploadPhoto(File(image.path));
      if (!mounted) return;

      final path = uploaded['path']?.toString();
      if (uploaded['success'] != true || path == null || path.isEmpty) {
        setState(() => _acting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              srTr('photo_upload_failed', 'Could not upload photo'),
            ),
          ),
        );
        return;
      }

      _stickToBottom = true;
      await _chat.send(
        widget.requestId,
        path,
        senderRole: widget.isDriver ? 'driver' : 'client',
        type: 'image',
        caption: caption,
      );
      if (mounted) setState(() => _acting = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _acting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            srTr('photo_upload_failed', 'Could not upload photo'),
          ),
        ),
      );
    }
  }

  bool _shouldBlockPriceInChat(String? status) {
    return status == 'claimed' || status == 'quoted';
  }

  /// Mirror of backend ServiceRequestChatService::containsPriceNegotiation.
  bool _containsPriceNegotiation(String text) {
    final normalized = text.trim();
    if (normalized.isEmpty) return false;

    final money = RegExp(
      r'(?:درهم|د\.?\s*م\.?|\bdh\b|\bmad\b|\bdhs\b|\beuro\b|\beur\b|\$|€|الثمن|السعر|سعر|ثمن|\bprice\b|\btotal\b|\bmontant\b|\bprix\b)',
      caseSensitive: false,
      unicode: true,
    );
    if (money.hasMatch(normalized)) return true;

    // 2+ digit amounts (e.g. 50, 150) — single digits still OK for quantities.
    if (RegExp(r'\d{2,}').hasMatch(normalized)) return true;

    return false;
  }

  Future<void> _acceptQuote() async {
    if (_acting) return;
    setState(() => _acting = true);
    final result = await ref
        .read(serviceRequestRepositoryProvider)
        .acceptQuote(widget.requestId, asDriver: widget.isDriver);
    if (mounted) {
      setState(() => _acting = false);
      if (result['success'] == true) {
        await _refreshRequest();
        final req = _request;
        if (req != null) _maybeKickDriverLiveTracking(req);
      }
    }
  }

  Future<void> _denyQuote() async {
    if (_acting) return;
    setState(() => _acting = true);
    final result = await ref
        .read(serviceRequestRepositoryProvider)
        .denyQuote(widget.requestId, asDriver: widget.isDriver);
    if (mounted) {
      setState(() => _acting = false);
      if (result['success'] == true) await _refreshRequest();
    }
  }

  Future<void> _sendOffer() async {
    final result = await AppBottomSheet.show<_OfferSheetResult>(
      context: context,
      title: srTr('send_price_offer', 'Send price offer'),
      child: _SendOfferSheet(
        requestId: widget.requestId,
        asDriver: widget.isDriver,
        request: _request,
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _acting = true);
    final api = await ref.read(serviceRequestRepositoryProvider).createQuote(
          widget.requestId,
          itemsAmount: result.itemsAmount,
          message: result.note,
          driverLatitude: result.driverLat,
          driverLongitude: result.driverLng,
          asDriver: widget.isDriver,
        );
    if (!mounted) return;
    setState(() => _acting = false);
    if (api['success'] == true) {
      await _refreshRequest();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(api['error_key']?.toString() ?? 'Failed')),
      );
    }
  }

  /// Driver: first offer while claimed, or counter when client offered.
  /// Client: only after driver has sent an offer (can respond / change it).
  bool _canSendOffer(ServiceRequestModel? req) {
    if (req == null || !_isNegotiating(req)) return false;
    if (_isWaitingOnOwnOffer(req)) return false;
    if (widget.isDriver) {
      return req.isClaimed || _canRespondToOffer(req);
    }
    return _canRespondToOffer(req);
  }

  /// Accept/Deny only if the pending offer was sent by the other party.
  bool _canRespondToOffer(ServiceRequestModel? req) {
    final quote = req?.activeQuote;
    if (req == null || quote == null || !req.isQuoted) return false;
    final mine = widget.isDriver ? 'driver' : 'client';
    return quote.proposedBy != mine;
  }

  bool _isWaitingOnOwnOffer(ServiceRequestModel? req) {
    final quote = req?.activeQuote;
    if (req == null || quote == null || !req.isQuoted) return false;
    final mine = widget.isDriver ? 'driver' : 'client';
    return quote.proposedBy == mine;
  }

  Future<void> _markDelivered() async {
    final ok = await AppDialog.confirm(
      context: context,
      title: srTr(
        'done_confirm_title',
        'Mark as done?',
        context: context,
      ),
      message: srTr(
        'done_confirm_message',
        'This tells the client the job is finished. They will need to confirm.',
        context: context,
      ),
      confirmLabel: srTr('done', 'Done', context: context),
      cancelLabel: srTr('cancel', 'Cancel', context: context),
      icon: Icons.task_alt_outlined,
    );
    if (ok != true || !mounted) return;

    setState(() => _acting = true);
    final result =
        await ref.read(serviceRequestRepositoryProvider).markDelivered(widget.requestId);
    if (mounted) {
      setState(() => _acting = false);
      if (result['success'] == true) await _refreshRequest();
    }
  }

  Future<void> _confirmComplete() async {
    final ok = await AppDialog.confirm(
      context: context,
      title: srTr(
        'confirm_complete_title',
        'Confirm completion?',
        context: context,
      ),
      message: srTr(
        'confirm_complete_message',
        'Confirm that you received everything and the request can be closed.',
        context: context,
      ),
      confirmLabel: srTr('confirm', 'Confirm', context: context),
      cancelLabel: srTr('cancel', 'Cancel', context: context),
      icon: Icons.check_circle_outline,
    );
    if (ok != true || !mounted) return;

    setState(() => _acting = true);
    // Capture driver before status refresh (needed for rating sheet).
    final driverBefore = _request?.driver;
    final publicIdBefore = _request?.publicId;
    final result = await ref
        .read(serviceRequestRepositoryProvider)
        .confirmComplete(widget.requestId);
    if (!mounted) return;
    setState(() => _acting = false);
    if (result['success'] != true) return;

    await _refreshRequest();
    if (!mounted) return;

    // Same as normal orders: ask how the driver was after delivery confirm.
    final driver = _request?.driver ?? driverBefore;
    final driverId = driver?.id ?? 0;
    if (driverId > 0) {
      final idLabel = (publicIdBefore != null && publicIdBefore.isNotEmpty)
          ? publicIdBefore
          : (_request?.publicId.isNotEmpty == true
              ? _request!.publicId
              : '#${widget.requestId}');
      await DriverRatingBottomSheet.show(
        context: context,
        ref: ref,
        driverId: driverId,
        driverName: driver?.name?.trim().isNotEmpty == true
            ? driver!.name!.trim()
            : srTr('driver', 'Driver', context: context),
        avatar: driver?.avatar,
        referenceLabel:
            '${srTr('request_label', 'Request', context: context)} $idLabel',
      );
    }
  }

  Future<void> _reportNotReceived() async {
    final noteCtrl = TextEditingController();
    bool? ok;
    var note = '';
    try {
      ok = await showDialog<bool>(
        context: context,
        barrierColor: AppColors.scrim.withValues(alpha: 0.45),
        builder: (dialogCtx) {
          return AppDialog(
            title: srTr(
              'not_received_title',
              'Didn’t receive it?',
              context: dialogCtx,
            ),
            icon: Icons.report_gmailerrorred_outlined,
            useYellowHeader: false,
            onClose: () => Navigator.of(dialogCtx).pop(false),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  srTr(
                    'not_received_message',
                    'We’ll notify the driver. You can still confirm later if it arrives.',
                    context: dialogCtx,
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: noteCtrl,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: InputDecoration(
                    hintText: srTr(
                      'not_received_note_hint',
                      'Optional note…',
                      context: dialogCtx,
                    ),
                    filled: true,
                    fillColor: AppColors.cream,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
              ],
            ),
            actions: [
              AppDialogButton(
                label: srTr('cancel', 'Cancel', context: dialogCtx),
                variant: AppDialogButtonVariant.secondary,
                onPressed: () => Navigator.of(dialogCtx).pop(false),
              ),
              AppDialogButton(
                label: srTr('report', 'Report', context: dialogCtx),
                onPressed: () => Navigator.of(dialogCtx).pop(true),
              ),
            ],
          );
        },
      );
      note = noteCtrl.text.trim();
    } finally {
      // Dialog route may still rebuild during the pop animation.
      final ctrl = noteCtrl;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ctrl.dispose();
      });
    }

    if (ok != true || !mounted) return;

    setState(() => _acting = true);
    final result = await ref
        .read(serviceRequestRepositoryProvider)
        .reportNotReceived(
          widget.requestId,
          message: note.isEmpty ? null : note,
        );
    if (!mounted) return;
    setState(() => _acting = false);
    if (result['success'] == true) {
      app_msg.MessageHandler.showMessage(
        context,
        'service_requests.success_driver_notified',
      );
      await _refreshRequest();
    } else {
      final errorKey = result['error_key']?.toString();
      if (errorKey != null && errorKey.isNotEmpty) {
        app_msg.MessageHandler.showMessage(context, errorKey);
      } else {
        app_msg.MessageHandler.showMessage(
          context,
          'service_requests.not_received_failed',
        );
      }
    }
  }

  Future<void> _openCancelPage() async {
    final req = _request;
    if (req == null) return;
    final cancelled = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceRequestCancelPage(
          request: req,
          isDriver: widget.isDriver,
        ),
      ),
    );
    if (cancelled == true && mounted) {
      await _refreshRequest();
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  bool _canCancelRequest(ServiceRequestModel? req) {
    if (req == null) return false;
    if (widget.isDriver) {
      return req.isClaimed || req.isQuoted || req.isAccepted;
    }
    return req.isOpen || req.isClaimed || req.isQuoted;
  }

  Widget _buildSiblingRequestsAction(String peerName) {
    final driverId = _request?.driver?.id ?? 0;
    if (driverId <= 0) return const SizedBox.shrink();

    final siblings = ref
        .watch(clientServiceRequestsProvider)
        .where((r) => (r.driver?.id ?? 0) == driverId && !r.isOpen)
        .toList();
    if (siblings.length <= 1) return const SizedBox.shrink();

    return IconButton(
      tooltip: srTr('view_all_requests', 'View all requests'),
      onPressed: () {
        // Replace current chat so switches never stack (one Back → chats list).
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => DriverRequestHistoryPage(
              driverName: peerName,
              requests: siblings,
              currentRequestId: widget.requestId,
            ),
          ),
        );
      },
      icon: Badge(
        label: Text('${siblings.length}'),
        child: const Icon(Icons.list_alt_rounded),
      ),
    );
  }

  String _statusLabel(String status) => srChatStatusLabel(status);

  @override
  void dispose() {
    _requestSyncDebounce?.cancel();
    _messagesSub?.cancel();
    _requestSyncSub?.cancel();
    _scrollController.removeListener(_onScrollPositionChanged);
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _chat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final req = _request;
    final peerName = widget.isDriver
        ? (req?.client?.name ?? srTr('client', 'Client'))
        : (req?.driver?.name ?? srTr('driver', 'Driver'));
    final peerAvatar =
        widget.isDriver ? req?.client?.avatar : req?.driver?.avatar;

    // Keep chat LTR: Arabic app locale was reversing layout + period placement.
    return Directionality(
      textDirection: srTextDirection(context),
      child: KeyboardDismissOnTap(
      child: Scaffold(
        backgroundColor: _chatBg,
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          elevation: 0.5,
          backgroundColor: const Color(0xFF075E54),
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          titleSpacing: 0,
          title: Row(
            children: [
              PeerAvatar(
                name: peerName,
                avatarUrl: peerAvatar,
                radius: 18,
                backgroundColor: Colors.white24,
                foregroundColor: Colors.white,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      peerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.start,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      req != null
                          ? _statusLabel(req.status)
                          : srTr('request_chat', 'Request chat'),
                      textAlign: TextAlign.start,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            if (!widget.isDriver) _buildSiblingRequestsAction(peerName),
            if (_canCancelRequest(req))
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (value) {
                  if (value == 'cancel') _openCancelPage();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'cancel',
                    child: Text(
                      srTr('cancel_request', 'Cancel request'),
                      style: const TextStyle(color: AppColors.primary),
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: Column(
          children: [
            if (req != null)
              _RequestContextBanner(
                request: req,
                isDriver: widget.isDriver,
                currentDriverId: widget.isDriver
                    ? ref.watch(currentDeliveryManIdProvider)
                    : null,
              ),
            if (req?.acceptedQuote != null &&
                (req!.isAccepted || req.isDelivered || req.isCompleted))
              _AgreedPriceStrip(
                quote: req.acceptedQuote!,
                request: req,
                isDriver: widget.isDriver,
                currentDriverId: widget.isDriver
                    ? ref.watch(currentDeliveryManIdProvider)
                    : null,
              ),
            // Bubbles stay WhatsApp-style (mine on right) even in Arabic UI.
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: _messages.isEmpty
                    ? _EmptyChatHint(
                        isDriver: widget.isDriver,
                        negotiating: _isNegotiating(req),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final m = _messages[index];
                          final mine = widget.isDriver
                              ? m.senderRole == 'driver'
                              : m.senderRole == 'client';
                          return _ChatBubble(
                            message: m,
                            isMine: mine,
                            isDriver: widget.isDriver,
                            bubbleMine: _bubbleMine,
                            bubbleTheirs: _bubbleTheirs,
                            onRetry: mine &&
                                    (m.isFailed || m.isPending) &&
                                    m.resolvedClientMsgId != null
                                ? () =>
                                    _chat.retryFailed(m.resolvedClientMsgId!)
                                : null,
                          );
                        },
                      ),
              ),
            ),
            if (_isNegotiating(req))
              Directionality(
                textDirection: srTextDirection(context),
                child: _NegotiationBottomBar(
                  isDriver: widget.isDriver,
                  quote: req?.activeQuote,
                  clientOfferAmount: req?.clientOfferAmount,
                  canRespond: _canRespondToOffer(req),
                  waitingOnOwn: _isWaitingOnOwnOffer(req),
                  canSendOffer: _canSendOffer(req),
                  acting: _acting,
                  onAccept: _acceptQuote,
                  onDeny: _denyQuote,
                  onSendOffer: _sendOffer,
                ),
              )
            else ...[
              if (widget.isDriver && req != null && req.isAccepted)
                Directionality(
                  textDirection: srTextDirection(context),
                  child: _CompletionActionBar(
                    isClientConfirm: false,
                    acting: _acting,
                    // Keep chat input fully visible — thin strip only.
                    compact: _composerEnabled,
                    includeBottomSafePad: !_composerEnabled,
                    onPressed: _markDelivered,
                  ),
                ),
              if (widget.isDriver && req != null && req.isDelivered)
                Directionality(
                  textDirection: srTextDirection(context),
                  child: _AwaitingClientConfirmBar(
                    includeBottomSafePad: !_composerEnabled,
                  ),
                ),
              if (!widget.isDriver && req != null && req.isDelivered)
                Directionality(
                  textDirection: srTextDirection(context),
                  child: _CompletionActionBar(
                    isClientConfirm: true,
                    acting: _acting,
                    compact: false,
                    includeBottomSafePad: !_composerEnabled,
                    onPressed: _confirmComplete,
                    onSecondary: _reportNotReceived,
                    secondaryLabel: srTr(
                      'not_received_cta',
                      'I didn’t receive it',
                    ),
                  ),
                ),
              if (_composerEnabled)
                Directionality(
                  textDirection: srTextDirection(context),
                  child: _ComposerBar(
                    controller: _textController,
                    focusNode: _focusNode,
                    onSend: _send,
                    onAttach: _attachPhoto,
                    attachEnabled: !_acting,
                  ),
                ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _OfferSheetResult {
  const _OfferSheetResult({
    required this.itemsAmount,
    this.note,
    this.driverLat,
    this.driverLng,
  });

  final double itemsAmount;
  final String? note;
  final double? driverLat;
  final double? driverLng;
}

class _SendOfferSheet extends ConsumerStatefulWidget {
  const _SendOfferSheet({
    required this.requestId,
    required this.asDriver,
    this.request,
  });

  final int requestId;
  final bool asDriver;
  final ServiceRequestModel? request;

  @override
  ConsumerState<_SendOfferSheet> createState() => _SendOfferSheetState();
}

class _SendOfferSheetState extends ConsumerState<_SendOfferSheet> {
  final _itemsCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  double? _driverLat;
  double? _driverLng;
  Map<String, dynamic>? _breakdown;
  bool _previewLoading = false;
  int _previewSeq = 0;

  @override
  void initState() {
    super.initState();
    _itemsCtrl.addListener(_onItemsChanged);
    if (widget.asDriver) {
      unawaited(_loadGps());
    } else {
      // Client offers use dashboard fee fallback (no driver GPS).
      _schedulePreview();
    }
  }

  @override
  void dispose() {
    _itemsCtrl.removeListener(_onItemsChanged);
    _itemsCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadGps() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      if (!mounted) return;
      _driverLat = pos.latitude;
      _driverLng = pos.longitude;
      _schedulePreview();
    } catch (e) {
    }
  }

  void _onItemsChanged() => _schedulePreview();

  void _schedulePreview() {
    final seq = ++_previewSeq;
    Future<void>.delayed(const Duration(milliseconds: 350), () async {
      if (!mounted || seq != _previewSeq) return;
      final items = double.tryParse(_itemsCtrl.text.trim());
      if (items == null || items < 0) {
        setState(() {
          _breakdown = null;
          _previewLoading = false;
        });
        return;
      }
      setState(() => _previewLoading = true);
      final breakdown =
          await ref.read(serviceRequestRepositoryProvider).previewQuote(
                widget.requestId,
                itemsAmount: items,
                driverLatitude: widget.asDriver ? _driverLat : null,
                driverLongitude: widget.asDriver ? _driverLng : null,
                asDriver: widget.asDriver,
              );
      if (!mounted || seq != _previewSeq) return;
      setState(() {
        _breakdown = breakdown;
        _previewLoading = false;
      });
    });
  }

  String _money(dynamic v) {
    final n = v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
    return srWholeAmount(n);
  }

  void _submit() {
    final items = double.tryParse(_itemsCtrl.text.trim());
    if (items == null || items < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(srTr('enter_valid_amount', 'Enter a valid amount')),
        ),
      );
      return;
    }
    final note = _noteCtrl.text.trim();
    final result = _OfferSheetResult(
      itemsAmount: items,
      note: note.isEmpty ? null : note,
      driverLat: _driverLat,
      driverLng: _driverLng,
    );
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pop(context, result);
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = _breakdown;
    final total = b == null ? null : _money(b['total']);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
          if (widget.request != null &&
              (widget.request!.hasShoppingItems ||
                  widget.request!.photos.isNotEmpty)) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F7F7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: ServiceRequestShoppingDetails(
                request: widget.request!,
                compact: true,
                showDescription: false,
              ),
            ),
            const SizedBox(height: 12),
          ],
          _OfferField(
            controller: _itemsCtrl,
            label: srTr('items_amount', 'Task / purchases (DH)'),
          ),
          const SizedBox(height: 12),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: b == null && !_previewLoading
                ? const SizedBox.shrink()
                : Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F7F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFD7E3D2)),
                    ),
                    child: _previewLoading && b == null
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          )
                        : Column(
                            children: [
                              _FeeRow(
                                label: srTr('items_amount_short', 'Task'),
                                value: '${_money(b!['items_amount'])} DH',
                              ),
                              _FeeRow(
                                label: srTr('delivery_fee_short', 'Delivery'),
                                value: '${_money(b['delivery_fee'])} DH',
                              ),
                              _FeeRow(
                                label: srTr('service_fee_short', 'Service'),
                                value: '${_money(b['service_fee'])} DH',
                              ),
                              const Divider(height: 16),
                              _FeeRow(
                                label: srTr('total_to_client', 'Total to client'),
                                value: '$total DH',
                                bold: true,
                              ),
                              if (_previewLoading)
                                const Padding(
                                  padding: EdgeInsets.only(top: 6),
                                  child: LinearProgressIndicator(minHeight: 2),
                                ),
                            ],
                          ),
                  ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: srTr('note_optional', 'Note (optional)'),
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: _submit,
              child: Text(
                total == null
                    ? srTr('send_offer', 'Send offer')
                    : srTr(
                        'send_offer_total',
                        'Send offer · {total} DH',
                        namedArgs: {'total': total},
                      ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FeeRow extends StatelessWidget {
  const _FeeRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 15 : 13,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: AppColors.ink,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.start,
              textDirection: srTextDirection(context),
              style: style.copyWith(
                color: bold ? AppColors.ink : AppColors.body,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _OfferField extends StatelessWidget {
  const _OfferField({required this.controller, required this.label});
  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }
}

class _RequestContextBanner extends StatelessWidget {
  const _RequestContextBanner({
    required this.request,
    required this.isDriver,
    this.currentDriverId,
  });
  final ServiceRequestModel request;
  final bool isDriver;
  final int? currentDriverId;

  bool get _locationRevealed =>
      request.isAccepted || request.isDelivered || request.isCompleted;

  bool get _hasDropoffCoords =>
      request.latitude != null && request.longitude != null;

  bool get _hasPickupCoords =>
      request.pickupLatitude != null && request.pickupLongitude != null;

  String? get _dropoffFull {
    final full = request.addressFull?.trim();
    if (full != null && full.isNotEmpty) return full;
    return null;
  }

  String? get _pickupFull {
    final full = request.pickupAddressFull?.trim();
    if (full != null && full.isNotEmpty) return full;
    return null;
  }

  String get _locationSummary {
    if (!_locationRevealed) {
      final from = request.pickupAddressApprox?.trim();
      final to = request.addressApprox?.trim();
      if (from != null &&
          from.isNotEmpty &&
          to != null &&
          to.isNotEmpty) {
        return '$from → $to';
      }
      if (to != null && to.isNotEmpty) return to;
      if (from != null && from.isNotEmpty) return from;
      return request.description;
    }
    final from = _pickupFull ?? request.pickupAddressApprox?.trim();
    final to = _dropoffFull ?? request.addressApprox?.trim();
    if (from != null &&
        from.isNotEmpty &&
        to != null &&
        to.isNotEmpty) {
      return '$from → $to';
    }
    if (to != null && to.isNotEmpty) return to;
    if (_hasDropoffCoords) {
      return srTr('delivery_pin_tap', 'Delivery pin — tap for map');
    }
    return srTr('no_street_address', 'No street address on this request');
  }

  void _openDropoffMap(BuildContext context) {
    openServiceRequestDeliveryMap(
      context: context,
      request: request,
      isDriver: isDriver,
      currentDriverId: currentDriverId,
    );
  }

  void _openPickupMap(BuildContext context) {
    openServiceRequestPickupMap(
      context: context,
      request: request,
      currentDriverId: currentDriverId,
    );
  }

  Widget _addressBlock({
    required BuildContext context,
    required BuildContext sheetContext,
    required String title,
    required String? approx,
    required String? full,
    required String? building,
    required String? floor,
    required String? notes,
    required bool hasCoords,
    required VoidCallback onOpenMap,
    required IconData icon,
  }) {
    final lockedText = approx?.trim().isNotEmpty == true
        ? approx!
        : srTr(
            'full_address_locked',
            'Full address unlocks after the client accepts your price offer.',
          );
    final revealedText = full ??
        (hasCoords
            ? srTr(
                'street_missing',
                'Street text missing — open the in-app map.',
              )
            : srTr(
                'no_address_saved',
                'No address was saved for this request.',
              ));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: _locationRevealed ? AppColors.primary : AppColors.muted,
            ),
            const SizedBox(width: 8),
            Text(
              _locationRevealed
                  ? title
                  : srTr('area_approx', 'Area (approx)'),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          !_locationRevealed ? lockedText : revealedText,
          textAlign: TextAlign.start,
          textDirection: srTextDirection(context),
          style: TextStyle(
            height: 1.35,
            color: _locationRevealed ? AppColors.ink : AppColors.muted,
          ),
        ),
        if (_locationRevealed &&
            building != null &&
            building.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            srTr(
              'building',
              'Building: {name}',
              namedArgs: {'name': building},
            ),
            textAlign: TextAlign.start,
          ),
        ],
        if (_locationRevealed && floor != null && floor.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            srTr(
              'floor',
              'Floor: {name}',
              namedArgs: {'name': floor},
            ),
            textAlign: TextAlign.start,
          ),
        ],
        if (_locationRevealed && notes != null && notes.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            srTr(
              'notes',
              'Notes: {text}',
              namedArgs: {'text': notes},
            ),
            textAlign: TextAlign.start,
            textDirection: srTextDirection(context),
          ),
        ],
        if (_locationRevealed && hasCoords && isDriver) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(sheetContext);
                onOpenMap();
              },
              icon: const Icon(Icons.map_outlined, size: 18),
              label: Text(srTr('open_in_app_map', 'Open in-app map')),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPickup = request.hasPickupLocation ||
        (request.pickupAddressApprox?.trim().isNotEmpty == true) ||
        (request.pickupAddressFull?.trim().isNotEmpty == true);

    return Material(
      color: const Color(0xFFF0EBE3),
      child: InkWell(
        onTap: () {
          showModalBottomSheet<void>(
            context: context,
            backgroundColor: Colors.white,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            builder: (sheetContext) => Directionality(
              textDirection: srTextDirection(context),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(
                      srTr('request_details', 'Request details'),
                      textAlign: TextAlign.start,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ServiceRequestShoppingDetails(request: request),
                    if (hasPickup) ...[
                      const SizedBox(height: 14),
                      _addressBlock(
                        context: context,
                        sheetContext: sheetContext,
                        title: srTr('from_location', 'From'),
                        approx: request.pickupAddressApprox,
                        full: _pickupFull,
                        building: request.pickupBuildingName,
                        floor: request.pickupFloor,
                        notes: request.pickupLocationNotes,
                        hasCoords: _hasPickupCoords,
                        onOpenMap: () => _openPickupMap(context),
                        icon: Icons.trip_origin,
                      ),
                    ],
                    const SizedBox(height: 14),
                    _addressBlock(
                      context: context,
                      sheetContext: sheetContext,
                      title: srTr('to_location', 'To'),
                      approx: request.addressApprox,
                      full: _dropoffFull,
                      building: request.buildingName,
                      floor: request.floor,
                      notes: null,
                      hasCoords: _hasDropoffCoords,
                      onOpenMap: () => _openDropoffMap(context),
                      icon: Icons.place_outlined,
                    ),
                    Builder(
                      builder: (_) {
                        final gift = GiftDeliveryInfo.fromPayload(
                          isGift: request.isGift,
                          recipientName: request.recipientName,
                          recipientPhone: request.recipientPhone,
                          locationNotes: request.locationNotes,
                          senderName: request.client?.name,
                          recipientAddress:
                              request.addressFull ?? request.addressApprox,
                        );
                        if (!gift.isGift) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: GiftDeliveryBanner(
                            info: gift,
                          ),
                        );
                      },
                    ),
                    if (_locationRevealed) ...[
                      Builder(
                        builder: (_) {
                          final gift = GiftDeliveryInfo.fromPayload(
                            isGift: request.isGift,
                            recipientName: request.recipientName,
                            recipientPhone: request.recipientPhone,
                            locationNotes: request.locationNotes,
                          );
                          final notes = gift.addressNotes?.trim();
                          if (notes == null || notes.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              srTr(
                                'notes',
                                'Notes: {text}',
                                namedArgs: {'text': notes},
                              ),
                              textAlign: TextAlign.start,
                              textDirection: srTextDirection(context),
                            ),
                          );
                        },
                      ),
                    ],
                    if (_locationRevealed &&
                        _hasDropoffCoords &&
                        !isDriver) ...[
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                          ),
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _openDropoffMap(context);
                          },
                          icon: const Icon(Icons.map_outlined),
                          label: Text(srTr('track_driver', 'Track driver')),
                        ),
                      ),
                    ],
                  ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                _locationRevealed ? Icons.place : Icons.info_outline,
                size: 16,
                color: _locationRevealed ? AppColors.primary : AppColors.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _locationSummary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  textDirection: srTextDirection(context),
                  style: TextStyle(
                    fontSize: 12,
                    color: _locationRevealed ? AppColors.ink : AppColors.body,
                    fontWeight:
                        _locationRevealed ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down,
                size: 18,
                color: AppColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _quoteHeadline(ServiceRequestQuote quote, double? clientOfferAmount) {
  if (quote.isProposedByClient) {
    return srTr('offer_from_client', 'Your price');
  }
  final acceptedYours = clientOfferAmount != null &&
      clientOfferAmount > 0 &&
      (quote.itemsAmount - clientOfferAmount).abs() < 0.01;
  return acceptedYours
      ? srTr('accepted_price_line', 'This driver accepted your price')
      : srTr('offered_price_line', 'This driver offered this price');
}

String _chatMoney(double value) {
  return '${srWholeAmount(value)} ${srTr('currency_short', 'DH')}';
}

class _QuotePriceBlock extends StatelessWidget {
  const _QuotePriceBlock({
    required this.quote,
    this.totalLabel,
  });

  final ServiceRequestQuote quote;
  final String? totalLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row(
          srTr('service_price_line', 'Price for this service'),
          _chatMoney(quote.itemsAmount),
        ),
        _row(
          srTr('row_delivery_fee', 'Delivery fee'),
          _chatMoney(quote.deliveryFee),
        ),
        if (quote.serviceFee > 0)
          _row(
            srTr('row_service_fee', 'Service fee'),
            _chatMoney(quote.serviceFee),
          ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  totalLabel ?? srTr('you_pay', 'You pay'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                _chatMoney(quote.total),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          srTr(
            'request_done_total_note',
            'This total is only to get the request done. Anything the driver buys for you is not included.',
          ),
          style: const TextStyle(
            fontSize: 11,
            height: 1.3,
            color: AppColors.muted,
          ),
        ),
      ],
    );
  }

  Widget _row(String label, String amount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.body,
              ),
            ),
          ),
          Text(
            amount,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _NegotiationBottomBar extends StatelessWidget {
  const _NegotiationBottomBar({
    required this.isDriver,
    required this.quote,
    this.clientOfferAmount,
    required this.canRespond,
    required this.waitingOnOwn,
    required this.canSendOffer,
    required this.acting,
    required this.onAccept,
    required this.onDeny,
    required this.onSendOffer,
  });

  final bool isDriver;
  final ServiceRequestQuote? quote;
  final double? clientOfferAmount;
  final bool canRespond;
  final bool waitingOnOwn;
  final bool canSendOffer;
  final bool acting;
  final VoidCallback onAccept;
  final VoidCallback onDeny;
  final VoidCallback onSendOffer;

  @override
  Widget build(BuildContext context) {
    final hint = isDriver
        ? srTr(
            'chat_locked_hint_driver',
            'Send a price offer. Chat opens after you both agree.',
          )
        : canRespond || waitingOnOwn
            ? srTr(
                'chat_locked_hint_client_offer',
                'Accept, decline, or change the price. Chat opens after you agree.',
              )
            : srTr(
                'chat_locked_hint_client_wait',
                'Waiting for the driver’s price offer. Chat opens after you agree.',
              );

    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lock_outline, size: 16, color: AppColors.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hint,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (canRespond && quote != null) ...[
                const SizedBox(height: 10),
                Text(
                  _quoteHeadline(quote!, clientOfferAmount),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 8),
                _QuotePriceBlock(
                  quote: quote!,
                  totalLabel: isDriver
                      ? srTr('client_pays_label', 'Client pays')
                      : srTr('you_pay', 'You pay'),
                ),
                if ((quote!.message ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    quote!.message!.trim(),
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: AppColors.body,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: acting ? null : onDeny,
                        child: Text(srTr('decline', 'Decline')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                        ),
                        onPressed: acting ? null : onAccept,
                        child: Text(
                          isDriver
                              ? srTr('accept', 'Accept')
                              : srTr(
                                  'accept_this_driver',
                                  'Accept this driver',
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (canSendOffer) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: acting ? null : onSendOffer,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(
                      srTr('change_offer', 'Change price'),
                    ),
                  ),
                ],
              ] else if (waitingOnOwn && quote != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8C5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.hourglass_top_rounded,
                        size: 18,
                        color: AppColors.navy,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              srTr(
                                'waiting_for_response',
                                'Waiting for the client to accept your price',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: AppColors.navy,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _QuotePriceBlock(
                              quote: quote!,
                              totalLabel: isDriver
                                  ? srTr('client_pays_label', 'Client pays')
                                  : srTr('you_pay', 'You pay'),
                            ),
                            if ((quote!.message ?? '').trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                quote!.message!.trim(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.3,
                                  color: AppColors.body,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (canSendOffer) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: acting ? null : onSendOffer,
                  icon: const Icon(Icons.sell_outlined),
                  label: Text(srTr('send_offer', 'Send offer')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AgreedPriceStrip extends StatelessWidget {
  const _AgreedPriceStrip({
    required this.quote,
    required this.request,
    required this.isDriver,
    this.currentDriverId,
  });
  final ServiceRequestQuote quote;
  final ServiceRequestModel request;
  final bool isDriver;
  final int? currentDriverId;

  void _openDropoffMap(BuildContext context) {
    openServiceRequestDeliveryMap(
      context: context,
      request: request,
      isDriver: isDriver,
      currentDriverId: currentDriverId,
    );
  }

  void _openPickupMap(BuildContext context) {
    openServiceRequestPickupMap(
      context: context,
      request: request,
      currentDriverId: currentDriverId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final toAddress = request.addressFull?.trim();
    final fromAddress = request.pickupAddressFull?.trim();
    final hasTo = toAddress != null && toAddress.isNotEmpty;
    final hasFrom = fromAddress != null && fromAddress.isNotEmpty;
    final hasDropoffCoords =
        request.latitude != null && request.longitude != null;
    final hasPickupCoords =
        request.pickupLatitude != null && request.pickupLongitude != null;
    final mapLink = isDriver
        ? srTr('open_to_map_arrow', 'Open To on map →')
        : srTr('track_driver_arrow', 'Track driver →');
    return Container(
      width: double.infinity,
      color: const Color(0xFFE7F5E8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            srTr(
              'agreed',
              'Agreed {amount} DH',
              namedArgs: {'amount': srWholeAmount(quote.total)},
            ),
            textAlign: TextAlign.start,
            textDirection: srTextDirection(context),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.success,
            ),
          ),
          if (hasFrom) ...[
            const SizedBox(height: 2),
            Text(
              '${srTr('from_location', 'From')}: $fromAddress',
              textAlign: TextAlign.start,
              textDirection: srTextDirection(context),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ],
          if (hasTo) ...[
            const SizedBox(height: 2),
            Text(
              '${srTr('to_location', 'To')}: $toAddress',
              textAlign: TextAlign.start,
              textDirection: srTextDirection(context),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ],
          if (isDriver && hasPickupCoords) ...[
            const SizedBox(height: 2),
            GestureDetector(
              onTap: () => _openPickupMap(context),
              child: Text(
                srTr('open_from_map_arrow', 'Open From on map →'),
                textAlign: TextAlign.start,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
          if (hasDropoffCoords) ...[
            const SizedBox(height: 2),
            GestureDetector(
              onTap: () => _openDropoffMap(context),
              child: Text(
                mapLink,
                textAlign: TextAlign.start,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
          if (isDriver) ..._driverContactRows(context),
        ],
      ),
    );
  }

  List<Widget> _driverContactRows(BuildContext context) {
    final rows = <Widget>[];

    // Someone else → recipient; for me → client.
    final contactPhone = request.driverContactPhone?.trim();
    if (contactPhone != null && contactPhone.isNotEmpty) {
      final label = request.isGift
          ? srTr('call_recipient', 'Call recipient')
          : srTr('call_customer', 'Call customer');
      final name = request.driverContactLabel;
      rows.add(const SizedBox(height: 6));
      rows.add(
        _PhoneCallRow(
          phone: contactPhone,
          name: name,
          callLabel: label,
        ),
      );
    }

    // Gift: also allow calling the sender (client) when available.
    if (request.isGift) {
      final senderPhone = request.client?.phone?.trim();
      final recipient = request.recipientPhone?.trim();
      if (senderPhone != null &&
          senderPhone.isNotEmpty &&
          senderPhone != recipient) {
        rows.add(const SizedBox(height: 4));
        rows.add(
          _PhoneCallRow(
            phone: senderPhone,
            name: request.client?.name,
            callLabel: srTr('call_sender', 'Call sender'),
          ),
        );
      }
    }

    return rows;
  }
}

class _PhoneCallRow extends StatelessWidget {
  const _PhoneCallRow({
    required this.phone,
    required this.callLabel,
    this.name,
  });

  final String phone;
  final String callLabel;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final display = (name != null && name!.trim().isNotEmpty)
        ? '${name!.trim()} · $phone'
        : phone;
    return Row(
      children: [
        const Icon(Icons.phone_rounded, size: 16, color: AppColors.success),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            display,
            textAlign: TextAlign.start,
            textDirection: srTextDirection(context),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
        TextButton.icon(
          onPressed: () => launchPhoneCall(phone),
          icon: const Icon(Icons.call, size: 15),
          label: Text(callLabel),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.success,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
        ),
      ],
    );
  }
}

class _EmptyChatHint extends StatelessWidget {
  const _EmptyChatHint({
    required this.isDriver,
    required this.negotiating,
  });

  final bool isDriver;
  final bool negotiating;

  @override
  Widget build(BuildContext context) {
    final String text;
    if (negotiating) {
      text = isDriver
          ? srTr(
              'empty_chat_hint_driver',
              'Send a price offer below.\nChat opens after you both agree.',
            )
          : srTr(
              'empty_chat_hint_client',
              'Wait for the driver’s price offer.\nYou can change it, then chat opens when you agree.',
            );
    } else {
      text = srTr(
        'empty_chat_hint_open',
        'Price agreed — you can chat here.',
      );
    }
    return Center(
      child: Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8C5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          textDirection: srTextDirection(context),
          style: const TextStyle(
            fontSize: 13,
            height: 1.35,
            color: AppColors.body,
          ),
        ),
      ),
    );
  }
}

/// Sticky status for driver after marking done — waiting on client confirm.
class _AwaitingClientConfirmBar extends StatelessWidget {
  const _AwaitingClientConfirmBar({this.includeBottomSafePad = false});

  final bool includeBottomSafePad;

  @override
  Widget build(BuildContext context) {
    final bottom =
        includeBottomSafePad ? MediaQuery.of(context).padding.bottom : 0.0;
    return Material(
      color: const Color(0xFFFFF8E8),
      elevation: 6,
      shadowColor: Colors.black12,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + bottom),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.hourglass_top_rounded,
              size: 18,
              color: Color(0xFFC97800),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                srTr(
                  'awaiting_client_confirm_hint',
                  'Marked as done. Waiting for the client to confirm.',
                ),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sticky bottom CTA for driver "Done" / client "Confirm".
/// Compact = thin strip above the composer (does not bury the chat input).
/// Full = large Confirm panel when the composer is closed (client after delivery).
class _CompletionActionBar extends StatelessWidget {
  const _CompletionActionBar({
    required this.isClientConfirm,
    required this.acting,
    required this.onPressed,
    this.compact = false,
    this.includeBottomSafePad = false,
    this.onSecondary,
    this.secondaryLabel,
  });

  final bool isClientConfirm;
  final bool acting;
  final VoidCallback onPressed;
  final bool compact;
  final bool includeBottomSafePad;
  final VoidCallback? onSecondary;
  final String? secondaryLabel;

  @override
  Widget build(BuildContext context) {
    final bottom =
        includeBottomSafePad ? MediaQuery.of(context).padding.bottom : 0.0;
    final label = isClientConfirm
        ? srTr('confirm', 'Confirm')
        : srTr('done', 'Done');
    final buttonColor =
        isClientConfirm ? const Color(0xFF128C7E) : AppColors.primary;

    if (compact) {
      return Material(
        color: const Color(0xFFF7FBF8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
          child: SizedBox(
            height: 40,
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: buttonColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: buttonColor.withValues(alpha: 0.45),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onPressed: acting ? null : onPressed,
              icon: acting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      isClientConfirm
                          ? Icons.check_circle_outline
                          : Icons.task_alt_outlined,
                      size: 18,
                    ),
              label: Text(label),
            ),
          ),
        ),
      );
    }

    final hint = isClientConfirm
        ? srTr(
            'confirm_delivery_hint',
            'Driver marked this as done. Tap Confirm to finish.',
          )
        : srTr(
            'mark_done_hint',
            'When the job is finished, tap Done so the client can confirm.',
          );

    return Material(
      color: Colors.white,
      elevation: 10,
      shadowColor: Colors.black26,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  isClientConfirm
                      ? Icons.check_circle_outline
                      : Icons.task_alt_outlined,
                  size: 18,
                  color: buttonColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hint,
                    style: TextStyle(
                      fontSize: isClientConfirm ? 13.5 : 12.5,
                      height: 1.35,
                      fontWeight:
                          isClientConfirm ? FontWeight.w600 : FontWeight.w500,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: isClientConfirm ? 52 : 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: buttonColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: buttonColor.withValues(alpha: 0.45),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: TextStyle(
                    fontSize: isClientConfirm ? 17 : 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
                onPressed: acting ? null : onPressed,
                child: acting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(label),
              ),
            ),
            if (onSecondary != null &&
                secondaryLabel != null &&
                secondaryLabel!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 44,
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: acting ? null : onSecondary,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    backgroundColor: const Color(0xFFFFF5F4),
                    disabledForegroundColor:
                        AppColors.primary.withValues(alpha: 0.45),
                    side: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.28),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(secondaryLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ComposerBar extends StatelessWidget {
  const _ComposerBar({
    required this.controller,
    required this.focusNode,
    required this.onSend,
    required this.onAttach,
    this.attachEnabled = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final bool attachEnabled;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Container(
      color: const Color(0xFFF0F0F0),
      padding: EdgeInsets.fromLTRB(8, 6, 8, 6 + bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: attachEnabled ? onAttach : null,
              child: SizedBox(
                width: 40,
                height: 44,
                child: Icon(
                  Icons.attach_file_rounded,
                  color: attachEnabled
                      ? const Color(0xFF54656F)
                      : AppColors.mutedSoft,
                  size: 22,
                ),
              ),
            ),
          ),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.send,
                textAlign: TextAlign.start,
                textDirection: srTextDirection(context),
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: srTr('message_hint', 'Message'),
                  hintTextDirection: srTextDirection(context),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Material(
            color: const Color(0xFF075E54),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onSend,
              child: const SizedBox(
                width: 44,
                height: 44,
                child: Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.message,
    required this.isMine,
    required this.isDriver,
    required this.bubbleMine,
    required this.bubbleTheirs,
    this.onRetry,
  });

  final ServiceRequestMessage message;
  final bool isMine;
  final bool isDriver;
  final Color bubbleMine;
  final Color bubbleTheirs;
  final VoidCallback? onRetry;

  String _timeLabel() {
    final raw = message.createdAt;
    if (raw == null || raw.isEmpty) return '';
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return '';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    if (message.type == 'price_offer') {
      final total = message.meta?['total'];
      final note = (message.meta?['message'] ?? '').toString().trim();
      return Align(
        alignment: Alignment.center,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(12),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.82,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                srTr('price_offer', 'Price offer'),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                total != null
                    ? '${srWholeAmountText('$total')} DH'
                    : message.body,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              if (note.isNotEmpty && note.toLowerCase() != 'null') ...[
                const SizedBox(height: 8),
                Text(
                  note,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: AppColors.body,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final isSystem = message.senderRole == 'system' ||
        const {'system', 'status', 'quote_accepted', 'quote_denied'}
            .contains(message.type);

    if (isSystem && message.type != 'price_offer') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.88,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFE2F2DA),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                srDisplaySystemMessage(
                  message.body,
                  context: context,
                  isDriver: isDriver,
                ),
                textAlign: TextAlign.center,
                textDirection: srTextDirection(context),
                style: const TextStyle(fontSize: 11.5, color: AppColors.body),
              ),
            ),
          ),
        ),
      );
    }

    if ((message.type == 'text' || message.type == 'image') &&
        message.body.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    final time = _timeLabel();
    final pending = message.isPending;
    final failed = message.isFailed;
    final maxBubble = MediaQuery.of(context).size.width * 0.78;
    final isImage = message.type == 'image';

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxBubble),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: onRetry,
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 2),
                padding: isImage
                    ? const EdgeInsets.fromLTRB(4, 4, 4, 4)
                    : const EdgeInsets.fromLTRB(10, 6, 10, 4),
                decoration: BoxDecoration(
                  color: isMine ? bubbleMine : bubbleTheirs,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(12),
                    topRight: const Radius.circular(12),
                    bottomLeft: Radius.circular(isMine ? 12 : 3),
                    bottomRight: Radius.circular(isMine ? 3 : 12),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 2,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (isImage) ...[
                      GestureDetector(
                        onTap: () {
                          final url = ImageHelper.getImageUrl(message.body);
                          if (url.isEmpty) return;
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                backgroundColor: Colors.black,
                                appBar: AppBar(
                                  backgroundColor: Colors.black,
                                  foregroundColor: Colors.white,
                                ),
                                body: Center(
                                  child: InteractiveViewer(
                                    child: Image.network(
                                      url,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            ImageHelper.getImageUrl(message.body),
                            width: maxBubble - 8,
                            height: 220,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: maxBubble - 8,
                              height: 120,
                              alignment: Alignment.center,
                              color: Colors.black12,
                              child: const Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                      ),
                      if (_imageCaption(message).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
                        child: Text(
                          _imageCaption(message),
                          textAlign: TextAlign.start,
                          textDirection: srTextDirection(context),
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.3,
                            color: AppColors.ink.withValues(
                              alpha: (pending || failed) ? 0.75 : 1,
                            ),
                          ),
                        ),
                      ),
                    ] else
                      Text(
                        message.body,
                        textAlign: TextAlign.start,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.3,
                          color: AppColors.ink.withValues(
                            alpha: (pending || failed) ? 0.75 : 1,
                          ),
                        ),
                      ),
                    if (message.wasRedacted)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          srTr(
                            'contact_hidden',
                            'Contact hidden — keep deals in-app',
                          ),
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.mutedSoft,
                          ),
                        ),
                      ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (failed && isMine) ...[
                          Text(
                            srTr(
                              'message_failed_tap',
                              'Not sent · tap to retry',
                            ),
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.primary,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.error_outline,
                            size: 14,
                            color: AppColors.primary,
                          ),
                        ] else if (pending && isMine) ...[
                          Text(
                            srTr('message_sending', 'Sending…'),
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.mutedSoft,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.access_time,
                            size: 13,
                            color: AppColors.mutedSoft,
                          ),
                        ] else if (time.isNotEmpty)
                          Text(
                            time,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.mutedSoft,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _imageCaption(ServiceRequestMessage message) {
  final raw = message.meta?['caption']?.toString().trim() ?? '';
  if (raw.isEmpty || raw.toLowerCase() == 'null') return '';
  return raw;
}

/// Preview before send. Pops the caption text to send, or null to close.
class _PhotoCaptionPage extends StatefulWidget {
  const _PhotoCaptionPage({required this.filePath});

  final String filePath;

  @override
  State<_PhotoCaptionPage> createState() => _PhotoCaptionPageState();
}

class _PhotoCaptionPageState extends State<_PhotoCaptionPage> {
  final _caption = TextEditingController();

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              child: Center(
                child: Image.file(
                  File(widget.filePath),
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          Material(
            color: const Color(0xFF1F2C34),
            child: Padding(
              padding: EdgeInsets.fromLTRB(8, 8, 8, 8 + bottom),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _caption,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 500,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      textDirection: srTextDirection(context),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: srTr('photo_caption_hint', 'Add a caption'),
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                        filled: true,
                        fillColor: const Color(0xFF2A3942),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: const Color(0xFF075E54),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () =>
                          Navigator.of(context).pop(_caption.text.trim()),
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          Icons.send_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
