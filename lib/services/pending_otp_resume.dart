import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Keeps a short-lived OTP session so leaving VerifyPage and coming back
/// does not force a new SMS (same code stays valid).
class PendingOtpResume {
  PendingOtpResume._({
    required this.phone,
    required this.flowType,
    required this.provider,
    required this.usingExternalSms,
    required this.sentAtMs,
    this.oldPhone,
    this.userId,
    this.userRole,
  });

  static const _prefsKey = 'pending_otp_resume_v1';
  static const ttl = Duration(minutes: 5);
  static const resendCooldown = Duration(seconds: 30);

  final String phone;
  final String flowType;
  final String provider;
  final bool usingExternalSms;
  final int sentAtMs;
  final String? oldPhone;
  final int? userId;
  final String? userRole;

  DateTime get sentAt => DateTime.fromMillisecondsSinceEpoch(sentAtMs);

  bool get isFresh =>
      DateTime.now().difference(sentAt) <= ttl;

  int get remainingResendSeconds {
    final elapsed = DateTime.now().difference(sentAt).inSeconds;
    final left = resendCooldown.inSeconds - elapsed;
    return left > 0 ? left : 0;
  }

  static String normalizePhone(String? phone) {
    final digits = (phone ?? '').replaceAll(RegExp(r'[^\d]'), '');
    if (digits.startsWith('212') && digits.length >= 12) {
      return digits.substring(3);
    }
    if (digits.startsWith('0') && digits.length == 10) {
      return digits.substring(1);
    }
    return digits;
  }

  static bool phonesMatch(String? a, String? b) {
    final na = normalizePhone(a);
    final nb = normalizePhone(b);
    return na.isNotEmpty && na == nb;
  }

  Map<String, dynamic> toJson() => {
        'phone': phone,
        'flowType': flowType,
        'provider': provider,
        'usingExternalSms': usingExternalSms,
        'sentAtMs': sentAtMs,
        if (oldPhone != null) 'oldPhone': oldPhone,
        if (userId != null) 'userId': userId,
        if (userRole != null) 'userRole': userRole,
      };

  static PendingOtpResume? fromJson(Map<String, dynamic> json) {
    final phone = json['phone']?.toString();
    final flowType = json['flowType']?.toString();
    final provider = json['provider']?.toString() ?? 'firebase';
    final sentAtMs = json['sentAtMs'];
    if (phone == null ||
        phone.isEmpty ||
        flowType == null ||
        flowType.isEmpty ||
        sentAtMs is! int) {
      return null;
    }
    return PendingOtpResume._(
      phone: phone,
      flowType: flowType,
      provider: provider,
      usingExternalSms: json['usingExternalSms'] == true,
      sentAtMs: sentAtMs,
      oldPhone: json['oldPhone']?.toString(),
      userId: json['userId'] is int ? json['userId'] as int : int.tryParse('${json['userId'] ?? ''}'),
      userRole: json['userRole']?.toString(),
    );
  }

  static Future<void> save({
    required String phone,
    required String flowType,
    required String provider,
    required bool usingExternalSms,
    String? oldPhone,
    int? userId,
    String? userRole,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final session = PendingOtpResume._(
        phone: phone,
        flowType: flowType,
        provider: provider,
        usingExternalSms: usingExternalSms,
        sentAtMs: DateTime.now().millisecondsSinceEpoch,
        oldPhone: oldPhone,
        userId: userId,
        userRole: userRole,
      );
      await prefs.setString(_prefsKey, jsonEncode(session.toJson()));
    } catch (_) {}
  }

  static Future<PendingOtpResume?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final session = fromJson(Map<String, dynamic>.from(decoded));
      if (session == null || !session.isFresh) {
        await clear();
        return null;
      }
      return session;
    } catch (_) {
      return null;
    }
  }

  static Future<PendingOtpResume?> loadMatching({
    required String phone,
    required String flowType,
  }) async {
    final session = await load();
    if (session == null) return null;
    if (session.flowType != flowType) return null;
    if (!phonesMatch(session.phone, phone)) return null;
    return session;
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (_) {}
  }
}
