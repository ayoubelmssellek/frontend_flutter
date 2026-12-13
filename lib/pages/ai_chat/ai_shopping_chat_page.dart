import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/pages/cart/cart_checkout_nav.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/repositories/ai_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/config/feature_flags_defaults.dart';
import 'package:food_app/services/feature_flags_service.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/utils/whole_dirham.dart';

/// AI shopping assistant: the user chats (Darija / French / Arabic),
/// the AI searches real products and assembles a cart proposal in-chat.
/// "Go to checkout" copies the proposal into CartService and opens the
/// existing checkout flow.
class AiShoppingChatPage extends ConsumerStatefulWidget {
  const AiShoppingChatPage({super.key});

  /// SharedPreferences key for the in-progress AI chat (cleared on logout).
  static const String sessionPrefsKey = 'ai_chat_session_v1';

  /// Wipe the saved conversation (call from logout so the next user
  /// never sees someone else's chat).
  static Future<void> clearPersistedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(sessionPrefsKey);
      // Also clear any legacy per-user keys if present.
      final keys = prefs.getKeys().where((k) => k.startsWith('ai_chat_session_'));
      for (final k in keys) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }

  @override
  ConsumerState<AiShoppingChatPage> createState() => _AiShoppingChatPageState();
}

/// WhatsApp-style "typing" indicator: three dots pulsing in a wave.
class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return SizedBox(
          height: 18,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (i) {
              // Each dot peaks one after the other (staggered wave).
              final t = (_controller.value - i * 0.22) % 1.0;
              final wave = t < 0.5 ? (t * 2) : (2 - t * 2); // 0→1→0
              return Padding(
                padding: EdgeInsets.only(right: i < 2 ? 6 : 0),
                child: Transform.translate(
                  offset: Offset(0, -4.5 * wave),
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primary
                          .withValues(alpha: 0.35 + 0.55 * wave),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}

class _ChatMessage {
  _ChatMessage({required this.role, required this.text, this.cart});

  final String role; // 'user' | 'model'
  final String text;
  final List<Map<String, dynamic>>? cart;

  Map<String, dynamic> toJson() => {
        'role': role,
        'text': text,
        if (cart != null) 'cart': cart,
      };

  static _ChatMessage? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final role = raw['role'];
    final text = raw['text'];
    if (role is! String || text is! String) return null;
    List<Map<String, dynamic>>? cart;
    if (raw['cart'] is List) {
      cart = [
        for (final item in raw['cart'] as List)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    }
    return _ChatMessage(role: role, text: text, cart: cart);
  }
}

class _AiShoppingChatPageState extends ConsumerState<AiShoppingChatPage> {
  final AiRepository _repo = AiRepository();
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  final List<_ChatMessage> _messages = [];
  late List<String> _suggestions = _timeBasedSuggestions();
  bool _sending = false;
  bool _checkingOut = false;
  /// Input RTL/LTR — ValueNotifier so changing direction does NOT rebuild the
  /// TextField via setState (that was breaking backspace/delete).
  final ValueNotifier<TextDirection> _inputDirection =
      ValueNotifier(TextDirection.ltr);

  @override
  void initState() {
    super.initState();
    FeatureFlagsService.instance.addListener(_onFlagsChanged);
    if (!FeatureFlagsService.instance.isOn(FeatureFlagKeys.clientAiAssistant)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.maybePop(context);
      });
      return;
    }
    _loadSession();
  }

  void _onFlagsChanged() {
    if (!FeatureFlagsService.instance.isOn(FeatureFlagKeys.clientAiAssistant) &&
        mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route != null && !route.isCurrent) return;
        Navigator.maybePop(context);
      });
    }
  }

  @override
  void dispose() {
    FeatureFlagsService.instance.removeListener(_onFlagsChanged);
    _inputDirection.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Suggestion chips that fit the moment (Morocco local time) — Darija Latin.
  static List<String> _timeBasedSuggestions() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 11) {
      return const [
        'Bghit chi ftour: khobz, 7lib, atay',
        'Bghit ftour khfif',
        'Ftour l juj dyal nass',
      ];
    }
    if (hour >= 11 && hour < 16) {
      return const [
        'Chno nakol f lghda?',
        'Bghit khodra w fawakih',
        'Bghit chi pizza',
      ];
    }
    if (hour >= 16 && hour < 22) {
      return const [
        'Chi 3cha khfif',
        'Bghit chi snacks',
        'Bghit pizza llyoum',
      ];
    }
    return const [
      'Chi snacks o mchrobat',
      'Bghit lmaa w 3assir',
      'Bghit chi dessert',
    ];
  }

  /// RTL for Arabic script (Darija in Arabic letters too), LTR otherwise.
  static TextDirection _directionOf(String text) {
    for (final code in text.runes) {
      // First strong character decides.
      if ((code >= 0x0600 && code <= 0x06FF) ||
          (code >= 0x0750 && code <= 0x077F) ||
          (code >= 0x08A0 && code <= 0x08FF)) {
        return TextDirection.rtl;
      }
      if ((code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A)) {
        return TextDirection.ltr;
      }
    }
    return TextDirection.ltr;
  }

  Future<String> _sessionKeyForCurrentUser() async {
    // Per-user key so accounts on the same phone never share a chat.
    try {
      final raw = await const FlutterSecureStorage().read(key: 'userData');
      if (raw != null && raw.isNotEmpty) {
        final user = json.decode(raw);
        if (user is Map && user['id'] != null) {
          return '${AiShoppingChatPage.sessionPrefsKey}_u${user['id']}';
        }
      }
    } catch (_) {}
    return AiShoppingChatPage.sessionPrefsKey;
  }

  Future<void> _loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = await _sessionKeyForCurrentUser();
      final raw = prefs.getString(key) ??
          prefs.getString(AiShoppingChatPage.sessionPrefsKey);
      if (raw == null || raw.isEmpty || !mounted) return;
      final decoded = json.decode(raw);
      if (decoded is! Map) return;
      // Ignore a session that belongs to another account id.
      final savedUserId = decoded['user_id'];
      try {
        final rawUser =
            await const FlutterSecureStorage().read(key: 'userData');
        if (rawUser != null) {
          final user = json.decode(rawUser);
          final currentId = user is Map ? user['id'] : null;
          if (savedUserId != null &&
              currentId != null &&
              '$savedUserId' != '$currentId') {
            return;
          }
        }
      } catch (_) {}
      final restored = <_ChatMessage>[
        for (final m in (decoded['messages'] as List? ?? const []))
          if (_ChatMessage.fromJson(m) != null) _ChatMessage.fromJson(m)!,
      ];
      final suggestions = <String>[
        for (final s in (decoded['suggestions'] as List? ?? const []))
          if (s is String && s.trim().isNotEmpty) s,
      ];
      if (restored.isEmpty) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(restored);
        if (suggestions.isNotEmpty) _suggestions = suggestions;
      });
      _scrollToEnd();
    } catch (_) {}
  }

  Future<void> _saveSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = await _sessionKeyForCurrentUser();
      dynamic userId;
      try {
        final rawUser =
            await const FlutterSecureStorage().read(key: 'userData');
        if (rawUser != null) {
          final user = json.decode(rawUser);
          if (user is Map) userId = user['id'];
        }
      } catch (_) {}
      final trimmed = _messages.length > 40
          ? _messages.sublist(_messages.length - 40)
          : _messages;
      await prefs.setString(
        key,
        json.encode({
          if (userId != null) 'user_id': userId,
          'messages': [for (final m in trimmed) m.toJson()],
          'suggestions': _suggestions,
        }),
      );
    } catch (_) {}
  }

  Future<void> _clearSession() async {
    setState(() {
      _messages.clear();
      _suggestions = _timeBasedSuggestions();
    });
    await AiShoppingChatPage.clearPersistedSession();
  }

  /// Keep history short — every extra turn is resent on each tool round (cost).
  List<Map<String, String>> _historyForApi() {
    final start = _messages.length > 12 ? _messages.length - 12 : 0;
    return _messages
        .sublist(start)
        .map((m) {
          var text = m.text;
          if (text.length > 1200) {
            text = '${text.substring(0, 1200)}…';
          }
          return {'role': m.role, 'text': text};
        })
        .toList(growable: false);
  }

  void _goToLogin() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
  }

  Future<void> _send(String raw) async {
    if (!ref.read(authStateProvider)) {
      _goToLogin();
      return;
    }
    final text = raw.trim();
    if (text.isEmpty || _sending) return;

    final history = _historyForApi();
    setState(() {
      _messages.add(_ChatMessage(role: 'user', text: text));
      _sending = true;
      _suggestions = const [];
    });
    _input.clear();
    _scrollToEnd();

    try {
      final res = await _repo.sendMessage(message: text, history: history);
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(
          role: 'model',
          text: res.reply,
          cart: res.cart.isNotEmpty ? res.cart : null,
        ));
        _suggestions = res.suggestions;
      });
    } on AiChatException catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(role: 'model', text: e.userMessage));
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(
          role: 'model',
          text:
              'Smahli, w9e3 chi mochkil. 3awd jarreb men ba3d. 🙏\n(Service momentanément indisponible)',
        ));
      });
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToEnd();
      unawaited(_saveSession());
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Latest proposed cart = the one on the newest model message that has one.
  List<Map<String, dynamic>>? get _latestCart {
    for (var i = _messages.length - 1; i >= 0; i--) {
      final cart = _messages[i].cart;
      if (cart != null && cart.isNotEmpty) return cart;
      if (_messages[i].role == 'user') continue;
    }
    return null;
  }

  Future<void> _goToCheckout(List<Map<String, dynamic>> items) async {
    if (_checkingOut) return;
    setState(() => _checkingOut = true);
    try {
      final cart = ref.read(cartServiceProvider);
      await cart.ensureInitialized();
      for (final item in items) {
        final qty = _itemQty(item);
        await cart.addItem(item, quantity: qty);
      }
      if (!mounted) return;
      await openCartCheckoutOrWeighableRequest(context, ref);
    } finally {
      if (mounted) setState(() => _checkingOut = false);
    }
  }

  int _itemQty(Map<String, dynamic> item) {
    final q = item['quantity'];
    if (q is int && q > 0) return q;
    final parsed = int.tryParse('$q');
    return (parsed != null && parsed > 0) ? parsed : 1;
  }

  double _itemPrice(Map<String, dynamic> item) {
    final p = item['final_price'] ?? item['price'];
    if (p is num) return p.toDouble();
    return double.tryParse('$p') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = ref.watch(authStateProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F7),
      appBar: AppBar(
        backgroundColor: AppColors.appBar,
        title: const Row(
          children: [
            Icon(Icons.auto_awesome, size: 20),
            SizedBox(width: 8),
            Text('Assistant Uniqque',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
          ],
        ),
        actions: [
          if (isLoggedIn && _messages.isNotEmpty)
            IconButton(
              tooltip: 'Conversation jdid',
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: _sending ? null : _clearSession,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _messages.isEmpty ? _buildIntro(isLoggedIn: isLoggedIn) : _buildMessages(),
            ),
            if (isLoggedIn && _suggestions.isNotEmpty) _buildSuggestionChips(),
            isLoggedIn ? _buildInputBar() : _buildLoginBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Connecte-toi bach t7der m3a l’assistant.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _goToLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: const Text(
                'Login',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntro({required bool isLoggedIn}) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.appBarAccent.withValues(alpha: 0.25),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.auto_awesome,
                size: 42, color: Color(0xFF8A7C00)),
          ),
          const SizedBox(height: 18),
          Text(
            isLoggedIn ? 'Goul liya ach bghiti 🛒' : 'Assistant Uniqque',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            isLoggedIn
                ? 'Kteb b darija, français ola العربية.\nAna n9elleb 3la lproducts w njehhez lik lcart.'
                : 'Connecte-toi bach t9der t7der m3aya w njehhez lik lcart.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: Colors.black54, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildMessages() {
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
      itemCount: _messages.length + (_sending ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _messages.length) return _buildTyping();
        final msg = _messages[index];
        final isUser = msg.role == 'user';
        return Column(
          crossAxisAlignment:
              isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Align(
              alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.78),
                decoration: BoxDecoration(
                  color: isUser ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(isUser ? 16 : 4),
                    bottomRight: Radius.circular(isUser ? 4 : 16),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  msg.text,
                  textDirection: _directionOf(msg.text),
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.4,
                    color: isUser ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ),
            if (msg.cart != null && msg.cart!.isNotEmpty)
              _buildCartCard(msg.cart!),
          ],
        );
      },
    );
  }

  Widget _buildTyping() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const _TypingDots(),
      ),
    );
  }

  Widget _buildCartCard(List<Map<String, dynamic>> items) {
    final total = items.fold<double>(
        0, (sum, it) => sum + _itemPrice(it) * _itemQty(it));
    final isLatest = identical(items, _latestCart);

    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 8),
      padding: const EdgeInsets.all(12),
      width: MediaQuery.of(context).size.width * 0.86,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.appBarAccent, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.shopping_cart_outlined, size: 18),
              SizedBox(width: 6),
              Text('Cart dyalek',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            ],
          ),
          const SizedBox(height: 8),
          ...items.map((item) {
            final image = (item['product_image'] ?? item['image'] ?? '')
                .toString();
            final name =
                (item['product_name'] ?? item['name'] ?? '').toString();
            final store = (item['restaurantName'] ?? '').toString();
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: image.isNotEmpty
                        ? Image.network(
                            image,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _imageFallback(),
                          )
                        : _imageFallback(),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600)),
                        if (store.isNotEmpty)
                          Text(store,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11.5, color: Colors.black45)),
                      ],
                    ),
                  ),
                  Text('x${_itemQty(item)}',
                      style: const TextStyle(
                          fontSize: 13, color: Colors.black54)),
                  const SizedBox(width: 10),
                  Text(
                    '${(_itemPrice(item) * _itemQty(item)).mad} MAD',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            );
          }),
          const Divider(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              Text('${total.mad} MAD',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppColors.primary)),
            ],
          ),
          if (isLatest) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed:
                    _checkingOut ? null : () => _goToCheckout(items),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                icon: _checkingOut
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.shopping_bag_outlined, size: 18),
                label: const Text('Sir n checkout',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _imageFallback() {
    return Container(
      width: 40,
      height: 40,
      color: const Color(0xFFEFEFEF),
      child: const Icon(Icons.fastfood_outlined,
          size: 20, color: Colors.black26),
    );
  }

  Widget _buildSuggestionChips() {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: _suggestions.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final s = _suggestions[i];
          return ActionChip(
            label: Text(s,
                textDirection: _directionOf(s),
                style: const TextStyle(fontSize: 12.5)),
            backgroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFFE0E0E0)),
            onPressed: _sending ? null : () => _send(s),
          );
        },
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
      color: Colors.white,
      child: Row(
        children: [
          Expanded(
            child: ValueListenableBuilder<TextDirection>(
              valueListenable: _inputDirection,
              builder: (context, dir, _) {
                return Directionality(
                  textDirection: dir,
                  child: TextField(
                    controller: _input,
                    textInputAction: TextInputAction.send,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 1,
                    maxLines: 4,
                    onChanged: (value) {
                      final next = _directionOf(value);
                      if (next != _inputDirection.value) {
                        _inputDirection.value = next;
                      }
                    },
                    onSubmitted: _send,
                    decoration: InputDecoration(
                      hintText: 'Goul ach bghiti...',
                      hintStyle: const TextStyle(
                          fontSize: 14, color: Colors.black38),
                      filled: true,
                      fillColor: const Color(0xFFF2F2F2),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: _sending ? AppColors.primaryDisabled : AppColors.primary,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _sending ? null : () => _send(_input.text),
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
