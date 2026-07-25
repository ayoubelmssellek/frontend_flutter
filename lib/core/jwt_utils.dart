import 'dart:convert';

/// Lightweight JWT helpers (no extra package). Access token only — refresh via API.
class JwtUtils {
  static Map<String, dynamic>? decodePayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final normalized = base64Url.normalize(parts[1]);
      final json = utf8.decode(base64Url.decode(normalized));
      final decoded = jsonDecode(json);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Seconds since epoch when token expires, or null if unknown.
  static int? expiryEpochSeconds(String token) {
    final payload = decodePayload(token);
    final exp = payload?['exp'];
    if (exp is int) return exp;
    if (exp is num) return exp.toInt();
    if (exp != null) return int.tryParse(exp.toString());
    return null;
  }

  static bool isExpired(String token, {Duration skew = const Duration(seconds: 30)}) {
    final exp = expiryEpochSeconds(token);
    if (exp == null) return false;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return now >= (exp - skew.inSeconds);
  }

  /// True if token expires within [within]. Never-expiring tokens (no exp) => false.
  static bool expiresWithin(String token, Duration within) {
    final exp = expiryEpochSeconds(token);
    if (exp == null) return false;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return exp - now <= within.inSeconds;
  }

  /// Token has no exp claim (server never-expire mode).
  static bool isNeverExpiring(String token) => expiryEpochSeconds(token) == null;
}
