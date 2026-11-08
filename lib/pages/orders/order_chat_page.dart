import 'dart:async';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/chat_unread_provider.dart';
import 'package:food_app/services/order_chat_controller.dart';
import 'package:food_app/services/order_chat_local_store.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/service_requests/peer_avatar.dart';

/// WhatsApp-style order chat (client ↔ driver). No offer/price UI.
class OrderChatPage extends StatefulWidget {
  const OrderChatPage({
    super.key,
    required this.orderId,
    required this.isDriver,
    this.peerName,
    this.peerAvatar,
    this.orderLabel,
    this.allowSend = true,
  });

  final int orderId;
  final bool isDriver;
  final String? peerName;
  final String? peerAvatar;
  final String? orderLabel;
  /// False when delivered/cancelled or accepted > 24h.
  final bool allowSend;

  @override
  State<OrderChatPage> createState() => _OrderChatPageState();
}

class _OrderChatPageState extends State<OrderChatPage> {
  static const _chatBg = Color(0xFFE8E2D6);
  static const _bubbleMine = Color(0xFFD9FDD3);
  static const _bubbleTheirs = Color(0xFFFFFFFF);
  static const _appBarGreen = Color(0xFF075E54);

  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  late final OrderChatController _chat;

  List<ServiceRequestMessage> _messages = const [];
  bool _stickToBottom = true;
  StreamSubscription<List<ServiceRequestMessage>>? _messagesSub;
  StreamSubscription<int>? _peerReadSub;
  int _peerLastReadMsgId = 0;

  String get _myRole => widget.isDriver ? 'driver' : 'client';

  String _tr(String key, String fallback) {
    try {
      final v = key.tr();
      return v == key ? fallback : v;
    } catch (_) {
      return fallback;
    }
  }

  @override
  void initState() {
    super.initState();
    _chat = OrderChatController();
    _scrollController.addListener(_onScrollPositionChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        final container = ProviderScope.containerOf(context);
        unawaited(
          container.read(chatUnreadProvider.notifier).clearOrder(widget.orderId),
        );
      } catch (_) {}
    });

    final peeked = OrderChatLocalStore.instance.peekMessages(widget.orderId);
    if (peeked != null && peeked.isNotEmpty) {
      _messages = peeked;
    }

    _messagesSub = _chat.messagesStream.listen((msgs) {
      if (!mounted) return;
      final jump = _messages.isEmpty && msgs.isNotEmpty;
      final prevLen = _messages.length;
      setState(() => _messages = msgs);
      unawaited(_chat.markReadUpToLatest());
      final grew = msgs.length > prevLen;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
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

    _peerReadSub = _chat.peerReadStream.listen((id) {
      if (!mounted) return;
      setState(() => _peerLastReadMsgId = id);
    });

    _chat.start(
      widget.orderId,
      chatRoomId: 'order_${widget.orderId}',
      myRole: _myRole,
    );
  }

  void _onScrollPositionChanged() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    _stickToBottom = pos.maxScrollExtent - pos.pixels < 80;
  }

  Future<void> _send() async {
    if (!widget.allowSend) return;
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    _textController.clear();
    _stickToBottom = true;
    await _chat.send(widget.orderId, text, senderRole: _myRole);
  }

  @override
  void dispose() {
    _messagesSub?.cancel();
    _peerReadSub?.cancel();
    _scrollController.removeListener(_onScrollPositionChanged);
    unawaited(_chat.dispose());
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final peerName = widget.peerName?.trim().isNotEmpty == true
        ? widget.peerName!.trim()
        : _tr('order_chat.title', 'Chat');
    final subtitle = widget.orderLabel?.trim().isNotEmpty == true
        ? widget.orderLabel!.trim()
        : _tr('order_chat.subtitle', 'Order chat');

    // Match service-request chat: locale direction for chrome, LTR bubbles.
    return Directionality(
      textDirection: srTextDirection(context),
      child: Scaffold(
        backgroundColor: _chatBg,
        appBar: AppBar(
          elevation: 0.5,
          backgroundColor: _appBarGreen,
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          titleSpacing: 0,
          title: Row(
            children: [
              PeerAvatar(
                name: peerName,
                avatarUrl: widget.peerAvatar,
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
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
        ),
        body: Column(
          children: [
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: _messages.isEmpty
                    ? Center(
                        child: Text(
                          _tr(
                            'order_chat.empty',
                            'Say hello — messages stay in the app.',
                          ),
                          textAlign: TextAlign.center,
                          textDirection: srTextDirection(context),
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      )
                    : Builder(
                        builder: (context) {
                          var lastMineIndex = -1;
                          for (var i = _messages.length - 1; i >= 0; i--) {
                            final msg = _messages[i];
                            if (msg.senderRole == _myRole &&
                                !msg.isPending &&
                                !msg.isFailed &&
                                msg.senderRole != 'system' &&
                                msg.type != 'system' &&
                                msg.type != 'status') {
                              lastMineIndex = i;
                              break;
                            }
                          }
                          var peerRepliedAfter = false;
                          if (lastMineIndex >= 0) {
                            for (var i = lastMineIndex + 1;
                                i < _messages.length;
                                i++) {
                              final msg = _messages[i];
                              if (msg.senderRole != _myRole &&
                                  msg.senderRole != 'system' &&
                                  msg.type != 'system' &&
                                  msg.type != 'status') {
                                peerRepliedAfter = true;
                                break;
                              }
                            }
                          }
                          return ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) {
                              final m = _messages[index];
                              final isMine = m.senderRole == _myRole;
                              return _OrderBubble(
                                message: m,
                                isMine: isMine,
                                bubbleMine: _bubbleMine,
                                bubbleTheirs: _bubbleTheirs,
                                showSeen: isMine &&
                                    index == lastMineIndex &&
                                    !peerRepliedAfter &&
                                    m.id > 0 &&
                                    _peerLastReadMsgId >= m.id,
                                onRetry: m.isFailed &&
                                        m.resolvedClientMsgId != null
                                    ? () => _chat
                                        .retryFailed(m.resolvedClientMsgId!)
                                    : null,
                              );
                            },
                          );
                        },
                      ),
              ),
            ),
            Directionality(
              textDirection: srTextDirection(context),
              child: widget.allowSend
                  ? _Composer(
                      controller: _textController,
                      focusNode: _focusNode,
                      onSend: _send,
                      hint: _tr('order_chat.hint', 'Type a message'),
                    )
                  : Material(
                      color: Colors.white,
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                          child: Text(
                            _tr(
                              'order_chat.closed',
                              'This chat is closed.',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF667781),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.onSend,
    required this.hint,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSend;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        color: const Color(0xFFF0F2F5),
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  minLines: 1,
                  maxLines: 5,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  decoration: InputDecoration(
                    hintText: hint,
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
              color: const Color(0xFF25A565),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onSend,
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(Icons.send_rounded, color: Colors.white, size: 22),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderBubble extends StatelessWidget {
  const _OrderBubble({
    required this.message,
    required this.isMine,
    required this.bubbleMine,
    required this.bubbleTheirs,
    this.showSeen = false,
    this.onRetry,
  });

  final ServiceRequestMessage message;
  final bool isMine;
  final Color bubbleMine;
  final Color bubbleTheirs;
  final bool showSeen;
  final VoidCallback? onRetry;

  String _t(String key, String fallback) {
    try {
      final v = key.tr();
      return v == key ? fallback : v;
    } catch (_) {
      return fallback;
    }
  }

  String _timeLabel() {
    final parsed = DateTime.tryParse(message.createdAt ?? '');
    if (parsed == null) return '';
    final local = parsed.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final isSystem = message.senderRole == 'system' ||
        message.type == 'system' ||
        message.type == 'status';

    if (isSystem) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFE2F2DA),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              message.body,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5, color: AppColors.body),
            ),
          ),
        ),
      );
    }

    final pending = message.isPending;
    final failed = message.isFailed;
    final maxBubble = MediaQuery.of(context).size.width * 0.78;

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
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                decoration: BoxDecoration(
                  color: isMine ? bubbleMine : bubbleTheirs,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(12),
                    topRight: const Radius.circular(12),
                    bottomLeft: Radius.circular(isMine ? 12 : 3),
                    bottomRight: Radius.circular(isMine ? 3 : 12),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      message.body,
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
                          _t('order_chat.contact_hidden', 'Contact hidden'),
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
                        if (failed)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Text(
                              _t(
                                'order_chat.failed_tap',
                                'Failed · tap to retry',
                              ),
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.red,
                              ),
                            ),
                          )
                        else if (pending)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Text(
                              _t('order_chat.sending', 'Sending…'),
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        Text(
                          _timeLabel(),
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (showSeen)
              Padding(
                padding: const EdgeInsets.only(top: 1, bottom: 4, right: 2),
                child: Text(
                  _t('order_chat.seen', 'Seen'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF667781),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
