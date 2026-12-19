// ignore_for_file: empty_catches

import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' hide MessageHandler;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:food_app/config/role_home_router.dart';
import 'package:food_app/router/app_router.dart';
import 'package:food_app/pages/delivery/not_approved_page.dart';
import 'package:food_app/pages/welcome/driver_download_dialog.dart';
import 'package:food_app/pages/auth/reset_password_page.dart';
import 'package:food_app/core/message_handler.dart'; // 🔥 ADDED
import 'package:food_app/core/error_mapper.dart'; // 🔥 ADDED
import 'package:easy_localization/easy_localization.dart'; // 🔥 ADDED for tr()
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_dialogs.dart';
import 'package:food_app/services/pending_otp_resume.dart';
import 'package:food_app/utils/keyboard_dismiss.dart';
import 'package:sms_autofill/sms_autofill.dart';
import 'package:smart_auth/smart_auth.dart';

class VerifyPage extends ConsumerStatefulWidget {
  final String flowType;
  final String phoneNumber;
  final Map<String, dynamic>? registrationData;
  final String? oldPhoneNumber;
  final int? userId;
  final String? userRole;

  const VerifyPage({
    super.key,
    required this.flowType,
    required this.phoneNumber,
    this.registrationData,
    this.oldPhoneNumber,
    this.userId,  
    this.userRole,
  });

  @override
  ConsumerState<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends ConsumerState<VerifyPage> {
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _otpFocusNode = FocusNode();

  Timer? _countdownTimer;
  int _countdown = 30;
  bool _isLoading = false;
  bool _isSendingOtp = false;
  bool _isResending = false;
  String? _errorMessage;
  bool _isFirebaseBlocked = false;
  int _blockTimeRemaining = 86400; // 24 hours in seconds
  /// false = Firebase SMS, true = Bird/Maileroo SMS fallback.
  bool _usingMaileroo = false;
  String _otpProvider = 'firebase';
  bool _completingAuth = false;
  bool _smsListenStarted = false;
  /// True after dispose / intentional leave — stops OTP toasts + SMS loops.
  bool _sessionClosed = false;
  bool _mailerooConsentListening = false;
  /// True after an OTP SMS was accepted — back confirms before leaving.
  bool _otpSent = false;
  /// Shown in [TextFieldPinAutoFill] (sms_autofill official widget).
  String _otpFieldCode = '';

  /// Android-only APIs (SMS Retriever / User Consent). iOS uses system Autofill.
  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    _otpFocusNode.requestFocus();
    // sms_autofill docs: start Retriever before the SMS is requested.
    // TextFieldPinAutoFill also listens; this arms the native receiver early.
    unawaited(_startSmsAutoRead(includeUserConsent: false));
    
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await _checkFirebaseBlockStatus();
        if (!mounted || _sessionClosed || _isFirebaseBlocked) return;
        // Same phone/flow within TTL → keep previous code, do not send again.
        if (await _tryResumePendingOtp()) return;
        // Production: Firebase first; Bird then Maileroo only if Firebase fails.
        await _sendInitialOTP();
      } catch (_) {}
    });
  }

  Future<bool> _tryResumePendingOtp() async {
    final session = await PendingOtpResume.loadMatching(
      phone: widget.phoneNumber,
      flowType: widget.flowType,
    );
    if (session == null) return false;

    if (!session.usingExternalSms) {
      final active = await FirebaseAuthService.isVerificationInProgress();
      if (!active) {
        await PendingOtpResume.clear();
        return false;
      }
    }

    if (!mounted || _sessionClosed) return false;
    setState(() {
      _usingMaileroo = session.usingExternalSms;
      _otpProvider = session.provider;
      _otpSent = true;
      _errorMessage = null;
    });
    _startCountdown(session.remainingResendSeconds);
    // Always arm User Consent — Firebase SMS often has no app hash.
    unawaited(_restartSmsAutoRead(includeUserConsent: true));
    if (mounted && !_sessionClosed) {
      MessageHandler.showMessage(context, 'verify.code_still_valid');
    }
    return true;
  }

  Future<void> _markOtpSent() async {
    _otpSent = true;
    await PendingOtpResume.save(
      phone: widget.phoneNumber,
      flowType: widget.flowType,
      provider: _otpProvider,
      usingExternalSms: _usingMaileroo,
      oldPhone: widget.oldPhoneNumber,
      userId: widget.userId,
      userRole: widget.userRole,
    );
  }

  /// Android SMS Retriever (needs app hash) + optional User Consent (no hash).
  /// iOS: no-op — Apple Security Code AutoFill uses [AutofillHints.oneTimeCode].
  Future<void> _startSmsAutoRead({bool includeUserConsent = false}) async {
    if (_sessionClosed || !_isAndroid) return;
    if (!_smsListenStarted) {
      _smsListenStarted = true;
      try {
        // Official sms_autofill usage: listen before/while OTP SMS is sent.
        await SmsAutoFill().listenForCode(smsCodeRegexPattern: r'\d{4,6}');
      } catch (_) {}
    }
    if (includeUserConsent) {
      unawaited(_listenUserConsentSms());
    }
  }

  Future<void> _restartSmsAutoRead({bool includeUserConsent = false}) async {
    if (_sessionClosed || !_isAndroid) return;
    try {
      await SmsAutoFill().unregisterListener();
    } catch (_) {}
    try {
      // Only remove if we are not mid-consent await — removing while the
      // system sheet is up can finish the Activity (app looks "closed").
      if (!_mailerooConsentListening) {
        SmartAuth.instance.removeUserConsentApiListener();
        SmartAuth.instance.removeSmsRetrieverApiListener();
      }
    } catch (_) {}
    _smsListenStarted = false;
    await _startSmsAutoRead(includeUserConsent: includeUserConsent);
  }

  Future<void> _listenUserConsentSms() async {
    if (!_isAndroid || _mailerooConsentListening || _sessionClosed) return;
    _mailerooConsentListening = true;
    try {
      // smart_auth / Google User Consent: call while waiting for the SMS.
      // Shows system "Allow app to read this message?" — no app hash required.
      for (var attempt = 0; attempt < 3; attempt++) {
        if (!mounted || _sessionClosed || _completingAuth) return;
        try {
          final res = await SmartAuth.instance.getSmsWithUserConsentApi();
          if (!mounted || _sessionClosed || _completingAuth) return;
          if (res.isCanceled) return;
          if (!res.hasData) {
            await Future.delayed(const Duration(milliseconds: 800));
            continue;
          }
          final data = res.requireData;
          final extracted = data.code ??
              RegExp(r'\b(\d{6})\b').firstMatch(data.sms)?.group(1);
          if (extracted != null && extracted.length == 6) {
            _applyDetectedOtp(extracted);
            return;
          }
        } catch (_) {
          if (_sessionClosed || !mounted) return;
          await Future.delayed(const Duration(seconds: 1));
        }
      }
    } finally {
      _mailerooConsentListening = false;
    }
  }

  void _applyDetectedOtp(String otp) {
    if (!mounted || _completingAuth || _isFirebaseBlocked) return;
    setState(() => _otpFieldCode = otp);
    _otpController.value = TextEditingValue(
      text: otp,
      selection: TextSelection.collapsed(offset: otp.length),
    );
    Future.microtask(() => _verifyCode());
  }

  /// Firebase SMS auto-retrieval (Android) — no manual code entry.
  void _onFirebaseAutoVerified(PhoneAuthCredential credential) {
    if (!mounted || _usingMaileroo || _completingAuth || _isFirebaseBlocked) {
      return;
    }
    final sms = credential.smsCode;
    if (sms != null && sms.isNotEmpty) {
      setState(() => _otpFieldCode = sms);
      _otpController.value = TextEditingValue(
        text: sms,
        selection: TextSelection.collapsed(offset: sms.length),
      );
    }
    Future.microtask(() => _verifyCode(alreadySignedIn: true));
  }

  String get _otpPurpose {
    switch (widget.flowType) {
      case 'client_register':
        return 'client_register';
      case 'driver_register':
        return 'driver_register';
      case 'forgot_password':
        return 'forgot_password';
      case 'change_phone':
      case 'phone_change':
        return 'change_phone';
      default:
        return widget.flowType;
    }
  }

  String _localizedOtpSendError(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return tr('error.otp_send_failed');
    if (value.contains('.') && !value.contains(' ')) {
      final translated = value.tr();
      if (translated != value) return translated;
    }
    return tr('error.otp_send_failed');
  }

  void _showOtpSendError(String? raw) {
    if (!mounted || _sessionClosed) return;
    final text = _localizedOtpSendError(raw);
    setState(() => _errorMessage = text);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 8),
      ),
    );
  }

  Future<void> _logFirebaseSend() async {
    try {
      await ApiClient.dio.post(
        '/otp/log-firebase-send',
        data: {
          'phone': widget.phoneNumber,
          'purpose': _otpPurpose,
          if (widget.userId != null) 'user_id': widget.userId,
          if (widget.oldPhoneNumber != null) 'old_phone': widget.oldPhoneNumber,
        },
      );
    } catch (_) {}
  }

  /// Bird or Maileroo SMS (Firebase fallback).
  /// Returns null on success, or a human-readable error string on failure.
  Future<String?> _sendFallbackSms({
    required String trigger,
    String? firebaseErrorCode,
    String? provider,
    bool announce = true,
    bool armConsent = true,
  }) async {
    // Listen for SMS before/while the provider sends — otherwise the message
    // can arrive before User Consent is armed and autofill never fires.
    if (armConsent && !_sessionClosed) {
      unawaited(_startSmsAutoRead(includeUserConsent: true));
    }
    try {
      final response = await ApiClient.dio.post(
        '/otp/send',
        data: {
          'phone': widget.phoneNumber,
          'purpose': _otpPurpose,
          'trigger': trigger,
          if (provider != null && provider.isNotEmpty) 'provider': provider,
          if (firebaseErrorCode != null && firebaseErrorCode.isNotEmpty)
            'firebase_error_code': firebaseErrorCode,
          if (widget.userId != null) 'user_id': widget.userId,
          if (widget.oldPhoneNumber != null) 'old_phone': widget.oldPhoneNumber,
        },
      );
      final ok = response.data is Map && response.data['success'] == true;
      if (!ok) {
        final data = response.data is Map ? response.data as Map : null;
        final errorKey = (data?['error_key'] ?? data?['message_key'])?.toString();
        if (errorKey != null && errorKey.isNotEmpty) return errorKey;
        final msg = data?['message'];
        return (msg is String && msg.isNotEmpty)
            ? msg
            : 'error.otp_send_failed';
      }
      // HTTP succeeded = SMS was accepted. Leaving the page is NOT a send failure.
      String used = provider ?? 'maileroo';
      final data = response.data['data'];
      if (data is Map && data['provider'] is String) {
        used = data['provider'] as String;
      }
      if (mounted && !_sessionClosed) {
        setState(() {
          _usingMaileroo = true; // means "external SMS OTP", not Firebase
          _otpProvider = used;
          _errorMessage = null;
        });
        _startCountdown();
        await _markOtpSent();
        if (announce) {
          MessageHandler.showMessage(context, 'success.otp_sent_sms');
        }
      }
      return null;
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = data is Map ? data['message'] : null;
      final errorKey = data is Map
          ? (data['error_key'] ?? data['message_key'])?.toString()
          : null;
      if (errorKey != null && errorKey.isNotEmpty) return errorKey;
      if (msg is String && msg.isNotEmpty) return msg;
      return 'error.otp_send_failed';
    } catch (e) {
      return 'error.otp_send_failed';
    }
  }

  /// Firebase SMS only. Throws [FirebaseAuthException] on real Firebase failure
  /// (from verificationFailed) so callers can fall back to Bird/Maileroo.
  Future<bool> _sendFirebaseOtp({bool announce = false}) async {
    await FirebaseAuthService.resendOTP(
      widget.phoneNumber,
      onAutoVerified: _onFirebaseAutoVerified,
    );
    if (!mounted) return false;
    if (_completingAuth) return true;
    setState(() {
      _usingMaileroo = false;
      _otpProvider = 'firebase';
    });
    _startCountdown();
    unawaited(_logFirebaseSend());
    await _markOtpSent();
    if (announce) {
      MessageHandler.showMessage(context, 'success.otp_sent_sms');
    }
    return true;
  }

  /// Firebase internal "Error code:39" / status 17499 = region/carrier SMS block
  /// (common for some +212 / MENA numbers). Not an app bug — use Bird/Maileroo.
  bool _isFirebaseRegionSmsBlock(FirebaseAuthException e) {
    final msg = (e.message ?? '').toLowerCase();
    return msg.contains('error code:39') ||
        msg.contains('error code: 39') ||
        msg.contains('17499') ||
        msg.contains('code:39');
  }

  /// Paid SMS only after Firebase reported verificationFailed with a real code.
  Future<void> _fallbackAfterFirebaseFailure(FirebaseAuthException e) async {
    final regionBlock = _isFirebaseRegionSmsBlock(e);
    debugPrint(
      '[OTP] Firebase failed → fallback '
      '(code=${e.code}, regionBlock=$regionBlock, message=${e.message})',
    );
    // Switch UI to external-SMS mode immediately so a late Firebase SMS
    // (log: "code received with no active retrieval session") is verified
    // against Bird/Maileroo, not the cleared Firebase session.
    if (mounted && !_sessionClosed) {
      setState(() {
        _usingMaileroo = true;
        _otpProvider = 'bird';
        _errorMessage = null;
      });
    }
    // Arm User Consent BEFORE the HTTP call — Bird/Maileroo has no Firebase
    // app-hash; SMS can arrive while the API is still returning.
    // Stay on this screen and accept the system consent sheet if it appears.
    if (!_sessionClosed && mounted) {
      unawaited(_restartSmsAutoRead(includeUserConsent: true));
    }
    final err = await _sendFallbackSms(
      trigger: 'firebase_failed',
      firebaseErrorCode: regionBlock ? 'error_code_39' : e.code,
      armConsent: false,
    );
    // Firebase failing is expected when we fall back — never toast Firebase's
    // error if Bird/Maileroo accepted the send.
    if (err != null && mounted && !_sessionClosed) {
      _showOtpSendError(err);
    }
  }

  Future<void> _sendInitialOTP() async {
      if (mounted) {
      setState(() {
        _isSendingOtp = true;
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      // Google/smart_auth: arm listeners at the same time as requesting SMS.
      // User Consent is required when Firebase SMS has no app hash
      // (common when SMS shows project.firebaseapp.com / reCAPTCHA path).
      unawaited(_restartSmsAutoRead(includeUserConsent: true));
      // Firebase FIRST. Bird then Maileroo only on FirebaseAuthException.
      await FirebaseAuthService.sendOTP(
        phoneNumber: widget.phoneNumber,
        onAutoVerified: _onFirebaseAutoVerified,
      );
      // Send already accepted by Firebase — leaving the page must NOT be treated
      // as failure (SMS can still arrive a few seconds later).
      if (!mounted || _sessionClosed) return;
      if (_completingAuth) return;
      // Never treat leftover/anonymous Firebase sessions as OTP success.
      // Only Instant Verification / SMS auto-retrieval (real phone user)
      // may complete without typing the code.
      final firebaseUser = FirebaseAuthService.getCurrentUser();
      if (firebaseUser != null &&
          !firebaseUser.isAnonymous &&
          (firebaseUser.phoneNumber?.isNotEmpty ?? false)) {
        Future.microtask(() => _verifyCode(alreadySignedIn: true));
        return;
      }
      setState(() {
        _usingMaileroo = false;
        _otpProvider = 'firebase';
        _errorMessage = null;
      });
      _startCountdown();
      unawaited(_logFirebaseSend());
      await _markOtpSent();
      if (mounted && !_sessionClosed) {
        MessageHandler.showMessage(context, 'success.otp_sent_sms');
      }
    } on FirebaseAuthException catch (e) {
      // Proof Firebase failed: PhoneAuthProvider.verificationFailed → e.code
      // e.g. too-many-requests, quota-exceeded, app-not-authorized, …
      await _fallbackAfterFirebaseFailure(e);
    } catch (e) {
      // App/network bug — do NOT spend Bird/Maileroo credits.
      debugPrint('[OTP] Non-Firebase error, no paid fallback: $e');
      if (mounted && !_sessionClosed) {
        _showOtpSendError('error.otp_send_failed');
      }
    } finally {
      if (mounted && !_sessionClosed) {
        setState(() {
          _isSendingOtp = false;
          if (!_completingAuth) _isLoading = false;
        });
      }
    }
  }

  Future<void> _checkFirebaseBlockStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final blockedUntil = prefs.getInt('firebase_blocked_until');
    
    if (blockedUntil != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now < blockedUntil) {
        if (mounted) {
          setState(() {
            _isFirebaseBlocked = true;
            _blockTimeRemaining = ((blockedUntil - now) ~/ 1000);
          });
        }
        _startBlockCountdown();
      } else {
        await prefs.remove('firebase_blocked_until');
      }
    }
  }

  void _startBlockCountdown() {
    Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_blockTimeRemaining > 0) {
        setState(() => _blockTimeRemaining--);
      } else {
        timer.cancel();
        setState(() => _isFirebaseBlocked = false);
        SharedPreferences.getInstance().then((prefs) {
          prefs.remove('firebase_blocked_until');
        });
      }
    });
  }

  void _startCountdown([int? fromSeconds]) {
    _countdownTimer?.cancel();
    _countdown = fromSeconds ?? 30;
    if (_countdown <= 0) {
      _countdown = 0;
      return;
    }
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_countdown > 0) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
      }
    });
  }

  void _onOtpChanged(String value) {
    setState(() => _errorMessage = null);
    
    final cleanValue = value.replaceAll(RegExp(r'[^0-9]'), '');
    
    if (cleanValue != value) {
      _otpController.text = cleanValue;
      _otpController.selection = TextSelection.collapsed(offset: cleanValue.length);
    }
    
    if (cleanValue.length == 6) {
      Future.delayed(const Duration(milliseconds: 300), () {
        _verifyCode();
      });
    }
  }

Future<void> _verifyCode({bool alreadySignedIn = false}) async {
  if (_isFirebaseBlocked) {
    if (mounted) {
      MessageHandler.showMessage(context, 'error.firebase_blocked');
    }
    return;
  }
  if (_completingAuth) return;

  final String code = _otpController.text.trim();
  
  if (!alreadySignedIn) {
  if (code.isEmpty) {
    setState(() => _errorMessage = tr('verify.errors.enter_code'));
    _otpFocusNode.requestFocus();
    return;
  }
  
  if (code.length != 6) {
    setState(() => _errorMessage = tr('verify.errors.code_length'));
    _otpFocusNode.requestFocus();
    return;
  }

  if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
    setState(() => _errorMessage = tr('verify.errors.code_numbers_only'));
    _otpFocusNode.requestFocus();
    return;
    }
  }

  _completingAuth = true;
  setState(() {
    _isLoading = true;
    _errorMessage = null;
  });

  try {
    if (alreadySignedIn) {
      _usingMaileroo = false;
      _otpProvider = 'firebase';
      unawaited(_logFirebaseSend());
    } else if (_usingMaileroo) {
      final response = await ApiClient.dio.post(
        '/otp/verify',
        data: {
          'phone': widget.phoneNumber,
          'code': code,
          'purpose': _otpPurpose,
          if (widget.userId != null) 'user_id': widget.userId,
          if (widget.oldPhoneNumber != null) 'old_phone': widget.oldPhoneNumber,
        },
      );
      final body = response.data;
      String? token;
      if (body is Map) {
        final data = body['data'];
        if (data is Map) {
          token = data['firebase_token']?.toString();
        }
      }
      if (token == null || token.isEmpty) {
        throw Exception('error.unknown');
      }
      await FirebaseAuthService.signInWithCustomToken(token);
      _otpProvider = 'maileroo';
    } else {
      await FirebaseAuthService.verifyOTP(code);
      _otpProvider = 'firebase';
    }

    final firebaseUid = FirebaseAuthService.getFirebaseUid();
    if (firebaseUid == null) {
      throw Exception(tr('verify.errors.firebase_uid_failed'));
    }
    
    final currentUser = FirebaseAuthService.getCurrentUser();
    if (currentUser == null) {
      throw Exception(tr('verify.errors.firebase_not_logged_in'));
    }
    
    await PendingOtpResume.clear();
    // Ends iOS/Android Autofill session after the code was consumed.
    TextInput.finishAutofillContext(shouldSave: false);
    
    switch (widget.flowType) {
      case 'client_register':
        await _completeClientRegistration(firebaseUid);
        break;
      case 'driver_register':
        await _completeDriverRegistration(firebaseUid);
        break;
      case 'forgot_password':
        await _handleForgotPassword(firebaseUid);
        break;
      case 'change_phone':
      case 'phone_change':
        await _handlePhoneChange(firebaseUid);
        break;
      default:
        if (mounted) {
          MessageHandler.showMessage(context, 'error.unknown_flow');
        }
    }
  } on FirebaseAuthException catch (e) {
    if (mounted) {
      MessageHandler.showMessage(
        context,
        FirebaseAuthService.getFirebaseErrorKey(e),
      );
    }
  } on DioException catch (e) {
    if (mounted) {
      MessageHandler.showMessage(context, ErrorMapper.handleDioError(e));
    }
  } catch (e) {
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
  } finally {
    _completingAuth = false;
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}

Future<void> _completeClientRegistration(String firebaseUid) async {
  try {
    final registrationData = widget.registrationData;
    
    if (registrationData == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.registration_data_missing');
      }
      return;
    }
    
    final Map<String, dynamic> requestData = {
      'name': registrationData['name'] ?? '',
      'phone': registrationData['phone'] ?? '',
      'password': registrationData['password'] ?? '',
      'password_confirmation': registrationData['password_confirmation'] ?? '',
      'firebase_uid': firebaseUid,
      'otp_provider': _otpProvider,
      'otp_channel': 'sms',
    };

    
    // 🔥 Step 1: Register client
    final result = await ref.read(registerClientProvider(requestData).future);
    
    // 🔥 Step 2: Handle ERROR response (NO token error check)
    if (result['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(result);
      
      // ✅ Just show the error - NO token error handling needed
      if (errorKey != null && mounted) {
        MessageHandler.showMessage(context, errorKey);
      }
      return;
    }

    // 🔥 Step 3: Clear old data and set NEW token
    await _clearOldUserData();
    
    final token = result['token'];
    if (token != null) {
      await SecureStorage.setToken(token.toString());
      await ApiClient.setAuthHeader();
    }
    
    // 🔥 Step 4: Set auth state
    ref.read(authStateProvider.notifier).state = true;
    ref.invalidate(currentUserProvider);

    // 🔥 Step 5: Get user data
    final userData = result['user'];
    
    if (userData == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_data_missing');
      }
      return;
    }
    
    // 🔥 Step 6: Send FCM token
    await _sendFcmTokenForUser(userData);
    
    // 🔥 Step 7: Show success message
    final messageKey = ErrorMapper.extractMessageKey(result);
    if (messageKey != null && mounted) {
      MessageHandler.showMessage(context, messageKey);
    }
    
    ref.invalidate(currentUserProvider);
    
    if (!mounted) return;
    
    // 🔥 Step 8: Navigate
    _navigateToHome(userData);
    
  } on DioException catch (e) {
    // 🔥 Handle network/API errors
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    ref.read(authStateProvider.notifier).state = false;
    
  } catch (e) {
    // 🔥 Handle any other error
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
    ref.read(authStateProvider.notifier).state = false;
    
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}

Future<void> _completeDriverRegistration(String firebaseUid) async {
  try {
    final registrationData = widget.registrationData;
    
    if (registrationData == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.registration_data_missing');
      }
      return;
    }
    
    final Map<String, dynamic> requestData = {
      'name': registrationData['name'] ?? '',
      'phone': registrationData['phone'] ?? '',
      'password': registrationData['password'] ?? '',
      'password_confirmation': registrationData['password_confirmation'] ?? '',
      'firebase_uid': firebaseUid,
      'avatar': registrationData['avatar'] ?? '',
      'otp_provider': _otpProvider,
      'otp_channel': 'sms',
    };
    
    // 🔥 Step 1: Register driver
    final result = await ref.read(deliveryDriverRegisterProvider(requestData).future);

    // 🔥 Step 2: Handle ERROR response (NO token error check - this is registration)
    if (result['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(result);
      
      if (errorKey != null && mounted) {
        MessageHandler.showMessage(context, errorKey);
      }
      return;
    }

    // 🔥 Step 3: Clear old data and set NEW token
    await _clearOldUserData();
    
    final token = result['token'];
    if (token != null) {
      await SecureStorage.setToken(token.toString());
      await ApiClient.setAuthHeader();
    }
    
    // 🔥 Step 4: Set auth state
    ref.read(authStateProvider.notifier).state = true;
    ref.invalidate(currentUserProvider);
    
    // 🔥 Step 5: Extract user data
    Map<String, dynamic>? userData;
    
    if (result.containsKey('user')) {
      userData = result['user'] as Map<String, dynamic>?;
    } else {
      // Try to extract user data from response
      userData = {};
      final keys = ['id', 'name', 'number_phone', 'status', 'role_name'];
      for (var key in keys) {
        if (result.containsKey(key)) {
          userData[key] = result[key];
        }
      }
    }
    
    if (userData == null || userData.isEmpty) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_data_missing');
      }
      return;
    }
    
    // 🔥 Step 6: Show success message
    final messageKey = ErrorMapper.extractMessageKey(result);
    if (messageKey != null && mounted) {
      MessageHandler.showMessage(context, messageKey);
    }
    
    ref.invalidate(currentUserProvider);
    
    if (!mounted) return;
    
    // 🔥 Step 7: Check status and navigate
    final status = userData['status']?.toString().toLowerCase() ?? 'pending';
    
    if (status == 'approved') {
      await _sendFcmTokenForUser(userData);
      _navigateToDeliveryHome();
    } else {
      final userForNotApproved = {
        'id': userData['id'] ?? result['id'] ?? 0,
        'name': userData['name'] ?? registrationData['name'],
        'number_phone': userData['number_phone'] ?? registrationData['phone'],
        'status': status,
        'role_name': userData['role_name'] ?? 'delivery_driver',
      };
      _navigateToNotApprovedPage(userForNotApproved);
    }
    
  } on DioException catch (e) {
    // 🔥 Handle network/API errors
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    ref.read(authStateProvider.notifier).state = false;
    
  } catch (e) {
    // 🔥 Handle any other error
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
    ref.read(authStateProvider.notifier).state = false;
    
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}
 
Future<void> _handleForgotPassword(String firebaseUid) async {
  try {
    final Map<String, dynamic> requestData = {
      'firebase_uid': firebaseUid,
      'purpose': 'forgot_password',
      'phone': widget.phoneNumber,
      'otp_provider': _otpProvider,
      'otp_channel': 'sms',
    };
    
    // 🔥 Step 1: Verify Firebase token
    final result = await ref.read(verifyFirebaseTokenProvider(requestData).future);
    
    // 🔥 Step 2: Handle ERROR response (NO token error check - user resetting password)
    if (result['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(result);
      
      if (errorKey != null && mounted) {
        MessageHandler.showMessage(context, errorKey);
      }
      return;
    }

    // 🔥 Step 3: Extract success message
    final messageKey = ErrorMapper.extractMessageKey(result);
    if (messageKey != null && mounted) {
      MessageHandler.showMessage(context, messageKey);
    }

    // 🔥 Step 4: Extract user data
    dynamic data = result['data'];
    Map<String, dynamic>? userData;
    
    if (data is Map<String, dynamic>) {
      // Check if data contains nested structure
      if (data.containsKey('success') && data['data'] != null) {
        // Nested structure: data -> data -> user
        final innerData = data['data'];
        if (innerData is Map<String, dynamic>) {
          userData = innerData['user'];
        }
      } else if (data.containsKey('user')) {
        // Direct structure: data -> user
        userData = data['user'];
      } else {
        // Data itself might be the user data
        userData = data;
      }
    }
    
    if (userData == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_data_missing');
      }
      return;
    }
    
    final userId = userData['id']?.toString();
    
    if (userId == null || userId.isEmpty) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_id_missing');
      }
      return;
    }
    
    // 🔥 Step 5: Navigate to reset password
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ResetPasswordPage(userId: int.tryParse(userId) ?? 0),
        ),
      );
    }
    
  } on DioException catch (e) {
    // 🔥 Handle network/API errors
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    
  } catch (e) {
    // 🔥 Handle any other error
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
    
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}

Future<void> _handlePhoneChange(String firebaseUid) async {
  try {
    // 🔥 Step 1: Get actual current phone from user data
    String? actualCurrentPhone = widget.oldPhoneNumber;
    
    try {
      final userResult = await ref.read(currentUserProvider.future);
      if (userResult['success'] == true && userResult['data'] != null) {
        final userData = userResult['data'];
        actualCurrentPhone = userData['number_phone']?.toString();
      }
    } catch (e) {
      // Ignore error, use widget.oldPhoneNumber
    }
    
    if (actualCurrentPhone == null || actualCurrentPhone.isEmpty) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.phone_not_found');
      }
      return;
    }
    
    final Map<String, dynamic> requestData = {
      'firebase_uid': firebaseUid,
      'purpose': 'change_phone',
      'phone': widget.phoneNumber,
      'old_phone': actualCurrentPhone,
      'user_id': widget.userId,
      'otp_provider': _otpProvider,
      'otp_channel': 'sms',
    };
    
    // 🔥 Step 2: Verify Firebase token and change phone
    final result = await ref.read(verifyFirebaseTokenProvider(requestData).future);
    
    // 🔥 Step 3: Handle ERROR response (YES token error check - user is authenticated)
    if (result['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(result);
      
      // ✅ Check for token errors (user is authenticated during phone change)
      if (errorKey != null && 
          ErrorMapper.getMessageType(errorKey) == 'token_error') {
        if (mounted) {
          MessageHandler.showMessage(context, 'auth.errors.unauthenticated');
        }
      } else if (errorKey != null && mounted) {
        MessageHandler.showMessage(context, errorKey);
      }
      return;
    }

    // 🔥 Step 4: Extract data
    final data = result['data'];
    
    if (data == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'validation.error_user_data_missing');
      }
      return;
    }
    
    final userData = data['user'];
    
    // 🔥 Step 5: Update local user data
    await _updateLocalUserData(userData);
    
    // 🔥 Step 6: Show success message
    final messageKey = ErrorMapper.extractMessageKey(result);
    if (messageKey != null && mounted) {
      MessageHandler.showMessage(context, messageKey);
    } else if (mounted) {
      // Fallback success message
      MessageHandler.showMessage(context, 'validation.success_phone_changed');
    }
    
    await Future.delayed(const Duration(milliseconds: 2));
    
    if (!mounted) return;
    
    // 🔥 Step 7: Navigate based on role
    final role = widget.userRole ?? userData?['role_name']?.toString().toLowerCase();
    if (role != null) {
      _navigateBasedOnRole(role);
    } else {
      Navigator.popUntil(context, (route) => route.isFirst);
    }
    
  } on DioException catch (e) {
    // 🔥 Handle network/API errors
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    
  } catch (e) {
    // 🔥 Handle any other error
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
    
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}
  
  Future<void> _updateLocalUserData(Map<String, dynamic>? userData) async {
    if (userData == null) return;
    
    try {
      final prefs = await SharedPreferences.getInstance();
      
      final currentUserJson = prefs.getString('current_user');
      if (currentUserJson != null) {
        final currentUser = jsonDecode(currentUserJson) as Map<String, dynamic>;
        currentUser['number_phone'] = userData['number_phone'];
        currentUser['firebase_uid'] = userData['firebase_uid'];
        
        await prefs.setString('current_user', jsonEncode(currentUser));
      }
      
      final token = userData['token']?.toString();
      if (token != null && token.isNotEmpty) {
        await SecureStorage.setToken(token);
        await ApiClient.setAuthHeader();
      }
      
    } catch (e) {
    }
  }

  Future<void> _clearOldUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('current_user');
      await prefs.remove('firebase_blocked_until');
      await SecureStorage.deleteToken();
      
      ref.read(authStateProvider.notifier).state = false;
    } catch (e) {
    }
  }

  Future<void> _sendFcmTokenForUser(Map<String, dynamic>? userData) async {
    try {
      if (userData == null) return;

      final role = userData['role_name']?.toString().toLowerCase();
      if (DriverAppMigrationConfig.shouldSkipClientFcmRegistration(role)) {
        return;
      }
      
      final ready = await resolveFcmToken();
      if (ready == null) return;
      await FirebaseMessaging.instance.deleteToken();
      final fcmToken = await FirebaseMessaging.instance.getToken();

      if (fcmToken != null) {
        await ref.read(updateFcmTokenProvider(fcmToken).future);
      }
    } catch (e) {
    }
  }

  void _navigateToHome(Map<String, dynamic>? userData) {
    if (userData == null) {
      // 🔥 UPDATED: استخدام النظام الجديد
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_data_not_found');
      }
      return;
    }
    
    final role = userData['role_name']?.toString().toLowerCase();
    if (role != null) {
      _navigateBasedOnRole(role);
    } else {
      // 🔥 UPDATED: استخدام النظام الجديد
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_role_not_found');
      }
    }
  }

  void _navigateBasedOnRole(String? role) {
    if (!mounted) return;
    
    if (role == null) {
      // 🔥 UPDATED: استخدام النظام الجديد
      MessageHandler.showMessage(context, 'error.user_role_not_found');
      return;
    }
    
    if (role == 'client' ||
        (DriverAppMigrationConfig.allowsInAppDriver &&
            DriverAppMigrationConfig.isDriverSideRole(role))) {
        AppRouter.goHome(RoleHomeRouter.homeForRole(role));
      return;
    }

    if (DriverAppMigrationConfig.isDriverSideRole(role)) {
      showDriverDownloadDialog(context);
      return;
    }

        MessageHandler.showMessage(context, 'error.unknown_role');
  }

  void _navigateToDeliveryHome() {
    if (!mounted) return;
    if (DriverAppMigrationConfig.allowsInAppDriver) {
    AppRouter.goHome(RoleHomeRouter.homeForRole('delivery_driver'));
    } else {
      showDriverDownloadDialog(context);
    }
  }

  void _navigateToNotApprovedPage(Map<String, dynamic> userData) {
    if (!mounted) return;
    if (DriverAppMigrationConfig.allowsInAppDriver) {
      AppRouter.goHome(
        NotApprovedPage(
          status: userData['status']?.toString() ?? 'pending',
          user: userData,
          fromVerifyPage: true,
        ),
      );
      return;
    }
    _navigateToDeliveryHome();
}

  void _clearOtpField() {
    setState(() => _otpFieldCode = '');
    _otpController.clear();
    _otpFocusNode.requestFocus();
  }

  /// iOS: Apple Security Code AutoFill via [AutofillHints.oneTimeCode] +
  /// [AutofillGroup] (QuickType bar). No app SMS API exists on iOS.
  /// Android: sms_autofill [TextFieldPinAutoFill] + Retriever/User Consent.
  Widget _buildOtpInputField() {
    final enabled = !_isFirebaseBlocked && !_completingAuth;
    const style = TextStyle(
      fontSize: 24,
      fontWeight: FontWeight.w700,
      color: AppColors.primary,
      letterSpacing: 8,
    );
    final decoration = InputDecoration(
      counterText: '',
      hintText: '••••••',
      hintStyle: TextStyle(
        fontSize: 24,
        color: _isFirebaseBlocked
            ? const Color(0xFFF0F0F0)
            : const Color(0xFF666666),
        letterSpacing: 8,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: _errorMessage != null
              ? AppColors.primary
              : const Color(0xFFF0F0F0),
          width: 2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 2,
        ),
      ),
      filled: true,
      fillColor: _errorMessage != null
          ? AppColors.primary.withOpacity(0.05)
          : white,
      contentPadding: const EdgeInsets.symmetric(
        vertical: 18,
        horizontal: 20,
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 2,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: AppColors.primary,
          width: 2,
        ),
      ),
    );

    final Widget field;
    if (_isIOS) {
      // Apple WWDC / Flutter docs: oneTimeCode + system keyboard + AutofillGroup.
      field = TextField(
        controller: _otpController,
        focusNode: _otpFocusNode,
        autofocus: true,
        enabled: enabled,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.oneTimeCode],
        autocorrect: false,
        enableSuggestions: false,
        textAlign: TextAlign.center,
        maxLength: 6,
        style: style,
        decoration: decoration,
        onChanged: enabled
            ? (code) {
                _otpFieldCode = code;
                _onOtpChanged(code);
              }
            : null,
        onSubmitted: enabled ? (_) => _verifyCode() : null,
      );
    } else {
      // Android: official sms_autofill widget (Retriever when SMS has app hash).
      field = TextFieldPinAutoFill(
        codeLength: 6,
        autoFocus: true,
        focusNode: _otpFocusNode,
        currentCode: _otpFieldCode,
        enabled: enabled,
        style: style,
        decoration: decoration,
        onCodeChanged: enabled
            ? (code) {
                _otpFieldCode = code;
                _otpController.value = TextEditingValue(
                  text: code,
                  selection: TextSelection.collapsed(offset: code.length),
                );
                _onOtpChanged(code);
              }
            : null,
        onCodeSubmitted: enabled ? (_) => _verifyCode() : null,
      );
    }

    // AutofillGroup is required for iOS QuickType OTP suggestions.
    return AutofillGroup(child: field);
  }




  Future<void> _resendCode() async {
    // Resend: Firebase first (with auto-detect); Maileroo if Firebase fails.
    if (_countdown > 0) return;
    
    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    try {
      // Retriever + User Consent (Firebase SMS may lack app hash).
      await _restartSmsAutoRead(includeUserConsent: true);
      String? fallbackErr;
      var sent = false;
      // Firebase first; Bird/Maileroo only on real FirebaseAuthException.
      try {
        sent = await _sendFirebaseOtp(announce: false);
      } on FirebaseAuthException catch (e) {
        debugPrint('[OTP] Resend Firebase failed (${e.code}) → fallback');
        fallbackErr = await _sendFallbackSms(
          trigger: 'resend',
          firebaseErrorCode: e.code,
          announce: false,
        );
        sent = fallbackErr == null;
      }
      if (sent && mounted && !_sessionClosed && !_completingAuth) {
        MessageHandler.showMessage(context, 'success.otp_resent');
      _clearOtpField();
      _otpFocusNode.requestFocus();
      } else if (!sent && mounted && !_sessionClosed) {
        _showOtpSendError(fallbackErr ?? 'error.otp_send_failed');
      }
    } catch (e) {
      if (mounted && !_sessionClosed) {
        MessageHandler.showMessage(context, 'error.unknown');
      }
    } finally {
      if (mounted && !_sessionClosed) {
        setState(() => _isResending = false);
      }
    }
  }

  Future<void> _handleBackRequest() async {
    if (_sessionClosed) return;
    if (_isLoading || _isSendingOtp || _mailerooConsentListening) return;

    if (_otpSent) {
      final leave = await AppDialog.confirm(
        context: context,
        title: tr('verify.leave_title'),
        message: tr('verify.leave_message'),
        confirmLabel: tr('verify.leave_confirm'),
        cancelLabel: tr('verify.leave_stay'),
        destructive: true,
      );
      if (!mounted || leave != true) return;
    }
    _leaveVerifyPage();
  }

  void _leaveVerifyPage() {
    if (_sessionClosed) return;
    _sessionClosed = true;
    // Drop any leftover error/success snackbars so the previous page
    // (forgot password / register) does not look like send failed.
    if (mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
    }
    // Keep PendingOtpResume so reopening VerifyPage can reuse the same SMS.
    // Let any in-flight consent await exit via the flag BEFORE removing
    // listeners — removing while the system sheet is open closes the app.
    if (_isAndroid) {
      try {
        SmsAutoFill().unregisterListener();
      } catch (_) {}
      if (!_mailerooConsentListening) {
        try {
          SmartAuth.instance.removeUserConsentApiListener();
          SmartAuth.instance.removeSmsRetrieverApiListener();
        } catch (_) {}
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _sessionClosed = true;
    if (_isAndroid) {
      try {
        SmsAutoFill().unregisterListener();
      } catch (_) {}
      // Never remove consent listener while its await is still running.
      if (!_mailerooConsentListening) {
        try {
          SmartAuth.instance.removeUserConsentApiListener();
          SmartAuth.instance.removeSmsRetrieverApiListener();
        } catch (_) {}
      }
    }
    _otpController.dispose();
    _otpFocusNode.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String blockMessage = '';
    if (_isFirebaseBlocked) {
      final hours = _blockTimeRemaining ~/ 3600;
      final minutes = (_blockTimeRemaining % 3600) ~/ 60;
      blockMessage = tr('verify.firebase_blocked_message', namedArgs: {
        'hours': hours.toString(),
        'minutes': minutes.toString(),
      });
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_handleBackRequest());
      },
      child: KeyboardDismissOnTap(
      child: Scaffold(
      backgroundColor: greyBg,
      resizeToAvoidBottomInset: true,
      appBar: AppChrome.bar(
        title: Text(_getPageTitle()),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios),
          onPressed: (_isLoading || _isSendingOtp || _mailerooConsentListening)
              ? null
              : () => unawaited(_handleBackRequest()),
        ),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.of(context).size.height - 
                         MediaQuery.of(context).padding.top - 
                         kToolbarHeight,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 20),
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1), // primaryYellow
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.primary.withOpacity(0.3), // primaryYellow
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    _getPageIcon(),
                    size: 30,
                    color: AppColors.primary, // secondaryRed
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  _getHeaderText(),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.black87,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _getDescriptionText(),
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF666666), // greyText
                    height: 1.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                
                if (_isFirebaseBlocked)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.1), // secondaryRed
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.primary), // secondaryRed
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning, color: AppColors.primary), // secondaryRed
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              blockMessage,
                              style: const TextStyle(
                                color: AppColors.primary, // secondaryRed
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                
                const SizedBox(height: 30),
                _buildOtpInputField(),
                const SizedBox(height: 12),
                
                if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: AppColors.primary, // secondaryRed
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                const SizedBox(height: 24),
                
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isFirebaseBlocked || _isLoading ? 
                        const Color(0xFFF0F0F0) : // lightGrey when disabled
                        AppColors.primary, // primaryYellow when enabled
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 2,
                      shadowColor: _isFirebaseBlocked || _isLoading ? 
                        Colors.transparent : 
                        AppColors.primary.withOpacity(0.3), // primaryYellow
                    ),
                    onPressed: _isFirebaseBlocked || _isLoading ? null : _verifyCode,
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              valueColor: AlwaysStoppedAnimation(Colors.white),
                            ),
                          )
                        : Text(
                            _getButtonText(),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _isFirebaseBlocked || _isLoading ? 
                                const Color(0xFF666666) : // greyText when disabled
                                Colors.white, // white when enabled
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 20),
                
                Column(
                  children: [
                    if (_isFirebaseBlocked)
                      Text(
                        tr('verify.firebase_blocked_temporarily'),
                        style: const TextStyle(
                          color: AppColors.primary, // secondaryRed
                          fontWeight: FontWeight.w500,
                          fontSize: 12,
                        ),
                      )
                    else if (_countdown > 0)
                      RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: tr('verify.resend_countdown_prefix'),
                              style: const TextStyle(
                                color: Color(0xFF666666), // greyText
                                fontWeight: FontWeight.w500,
                                fontSize: 12,
                              ),
                            ),
                            TextSpan(
                              text: "$_countdown ",
                              style: const TextStyle(
                                color: AppColors.primary, // primaryYellow
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            TextSpan(
                              text: tr('verify.resend_countdown_suffix'),
                              style: const TextStyle(
                                color: Color(0xFF666666), // greyText
                                fontWeight: FontWeight.w500,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (_isResending)
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          valueColor: AlwaysStoppedAnimation(AppColors.primary), // primaryYellow
                        ),
                      )
                    else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            tr('verify.didnt_receive_code'),
                            style: const TextStyle(
                              color: Color(0xFF666666), // greyText
                              fontWeight: FontWeight.w500,
                              fontSize: 12,
                            ),
                          ),
                          GestureDetector(
                            onTap: _isFirebaseBlocked ? null : _resendCode,
                            child: Text(
                              tr('verify.resend'),
                              style: TextStyle(
                                color: _isFirebaseBlocked ? 
                                  const Color(0xFFF0F0F0) : // lightGrey when disabled
                                  AppColors.primary, // primaryYellow when enabled
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
            ),
          ),
        ),
      ),
    );
  }

  String _getPageTitle() {
    switch (widget.flowType) {
      case 'forgot_password':
        return tr('verify.page_title.forgot_password');
      case 'change_phone':
        return tr('verify.page_title.change_phone');
      default:
        return tr('verify.page_title.default');
    }
  }

  IconData _getPageIcon() {
    switch (widget.flowType) {
      case 'forgot_password':
        return Icons.lock_reset;
      case 'change_phone':
        return Icons.phone_android;
      default:
        return Icons.verified_user;
    }
  }

  String _getHeaderText() {
    switch (widget.flowType) {
      case 'forgot_password':
        return tr('verify.header.forgot_password');
      case 'change_phone':
        return tr('verify.header.change_phone');
      default:
        return tr('verify.header.default');
    }
  }

  String _getDescriptionText() {
    switch (widget.flowType) {
      case 'forgot_password':
        return tr('verify.description.forgot_password', namedArgs: {'phone': widget.phoneNumber});
      case 'change_phone':
        return tr('verify.description.change_phone', namedArgs: {'phone': widget.phoneNumber});
      default:
        return tr('verify.description.default', namedArgs: {'phone': widget.phoneNumber});
    }
  }

  String _getButtonText() {
    switch (widget.flowType) {
      case 'forgot_password':
        return tr('verify.button.forgot_password');
      case 'change_phone':
        return tr('verify.button.change_phone');
      default:
        return tr('verify.button.default');
    }
  }
}