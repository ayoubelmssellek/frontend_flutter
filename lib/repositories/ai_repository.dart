import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';

/// AI shopping assistant backend bridge.
///
/// POST /ai/chat
///   body: { message, history: [{role: 'user'|'model', text}] }
///   resp: { success, data: { reply, cart: [items], suggestions: [strings] } }
/// Cart items carry everything CartService.addItem needs:
///   id, product_name, price, product_image, business_owner_id,
///   restaurantName, quantity.
class AiRepository {
  Future<AiChatResult> sendMessage({
    required String message,
    required List<Map<String, String>> history,
  }) async {
    await ApiClient.setAuthHeader();
    try {
      final res = await ApiClient.dio.post(
        '/ai/chat',
        data: {
          'message': message,
          'history': history,
        },
      );

      final body = res.data;
      if (body is Map && body['success'] == false) {
        throw AiChatException(
          errorKey: body['error_key']?.toString() ?? 'ai.unavailable',
          statusCode: res.statusCode,
          serverMessage: body['message']?.toString(),
        );
      }
      if (body is Map && body['data'] is Map) {
        final data = Map<String, dynamic>.from(body['data'] as Map);
        final cart = <Map<String, dynamic>>[];
        if (data['cart'] is List) {
          for (final item in data['cart'] as List) {
            if (item is Map) cart.add(Map<String, dynamic>.from(item));
          }
        }
        final suggestions = <String>[];
        if (data['suggestions'] is List) {
          for (final s in data['suggestions'] as List) {
            if (s is String && s.trim().isNotEmpty) suggestions.add(s.trim());
          }
        }
        // Belt-and-suspenders: never show a leaked JSON envelope in the bubble.
        final unwrapped = _unwrapReplyEnvelope((data['reply'] ?? '').toString());
        return AiChatResult(
          reply: unwrapped.reply,
          cart: cart.isNotEmpty ? cart : unwrapped.cart,
          suggestions:
              suggestions.isNotEmpty ? suggestions : unwrapped.suggestions,
        );
      }

      throw AiChatException(
        errorKey: 'ai.bad_response',
        statusCode: res.statusCode,
        serverMessage: 'Unexpected AI response shape',
      );
    } on AiChatException {
      rethrow;
    } on DioException catch (e) {
      final data = e.response?.data;
      final key = data is Map ? data['error_key']?.toString() : null;
      final msg = data is Map ? data['message']?.toString() : null;
      throw AiChatException(
        errorKey: key ?? 'ai.unavailable',
        statusCode: e.response?.statusCode,
        serverMessage: msg ?? e.message,
      );
    }
  }
}

class AiChatResult {
  const AiChatResult({
    required this.reply,
    required this.cart,
    required this.suggestions,
  });

  final String reply;

  /// Full proposed cart (AI returns the complete current cart every turn).
  final List<Map<String, dynamic>> cart;

  /// Quick-reply chips.
  final List<String> suggestions;
}

/// If [reply] is a raw `{reply,cart,suggestions}` blob (or two glued together),
/// unwrap the human text so the chat never shows JSON.
({String reply, List<Map<String, dynamic>> cart, List<String> suggestions})
    _unwrapReplyEnvelope(String reply) {
  const fallback = 'Smahli, ma fhemtch. 3awd goulha liya.';
  final trimmed = reply.trim();
  if (trimmed.isEmpty) {
    return (reply: fallback, cart: const [], suggestions: const []);
  }
  final looksJson = trimmed.startsWith('{') ||
      trimmed.startsWith('[') ||
      trimmed.startsWith('```');
  if (!looksJson) {
    return (reply: reply, cart: const [], suggestions: const []);
  }

  Map<String, dynamic>? decoded = _tryDecodeMap(trimmed);
  if (decoded == null) {
    final start = trimmed.indexOf('{');
    final glued = trimmed.indexOf('}{');
    if (start >= 0) {
      final firstEnd = glued > start ? glued : trimmed.lastIndexOf('}');
      if (firstEnd > start) {
        decoded = _tryDecodeMap(trimmed.substring(start, firstEnd + 1));
      }
    }
  }

  if (decoded == null) {
    return (reply: fallback, cart: const [], suggestions: const []);
  }

  final innerReply = (decoded['reply'] ?? '').toString().trim();
  final cart = <Map<String, dynamic>>[];
  final rawCart = decoded['cart'];
  if (rawCart is List) {
    for (final item in rawCart) {
      if (item is Map) cart.add(Map<String, dynamic>.from(item));
    }
  }
  final suggestions = <String>[];
  final rawSuggestions = decoded['suggestions'];
  if (rawSuggestions is List) {
    for (final s in rawSuggestions) {
      if (s is String && s.trim().isNotEmpty) suggestions.add(s.trim());
    }
  }

  return (
    reply: innerReply.isNotEmpty ? innerReply : fallback,
    cart: cart,
    suggestions: suggestions,
  );
}

Map<String, dynamic>? _tryDecodeMap(String raw) {
  try {
    var text = raw.trim();
    if (text.startsWith('```')) {
      text = text.replaceFirst(RegExp(r'^```(?:json)?\s*', multiLine: true), '');
      text = text.replaceFirst(RegExp(r'\s*```$', multiLine: true), '');
      text = text.trim();
    }
    final parsed = jsonDecode(text);
    if (parsed is Map) return Map<String, dynamic>.from(parsed);
  } catch (_) {}
  return null;
}

class AiChatException implements Exception {
  AiChatException({
    required this.errorKey,
    this.statusCode,
    this.serverMessage,
  });

  final String errorKey;
  final int? statusCode;
  final String? serverMessage;

  String get userMessage {
    final base = switch (errorKey) {
      'ai.cooldown' =>
        'Sber chwiya, 3awd ba3d seconds. ⏳\n(Attends un moment avant de renvoyer)',
      'ai.limit_daily_user' ||
      'ai.limit_tokens_user' =>
        'Wslti l 7add dyal lyoum. 3awd ghedda. 🙏\n(Limite quotidienne atteinte)',
      'ai.limit_daily_global' ||
      'ai.limit_tokens_global' ||
      'ai.limit_reached' =>
        'L\'assistant mzyan full daba. 3awd men ba3d. 🙏\n(Capacité AI atteinte pour aujourd\'hui)',
      'ai.disabled' =>
        'L\'assistant makhdmach daba. 🙏\n(Assistant désactivé)',
      _ =>
        'Smahli, w9e3 chi mochkil. 3awd jarreb men ba3d. 🙏\n(Service momentanément indisponible)',
    };
    // Short server detail so you can match it in AI Analytics.
    final detail = (serverMessage ?? '').trim();
    if (detail.isEmpty) {
      return '$base\n[$errorKey${statusCode != null ? ' · HTTP $statusCode' : ''}]';
    }
    final short =
        detail.length > 160 ? '${detail.substring(0, 160)}…' : detail;
    return '$base\n[$errorKey] $short';
  }
}
