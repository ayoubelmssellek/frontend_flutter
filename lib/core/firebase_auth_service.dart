// ignore_for_file: empty_catches

import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:food_app/core/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FirebaseAuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  
  // Private state variables
  static String _verificationId = '';
  static bool _isCodeSent = false;
  static String? _currentPhone;
  
  // Load state from SharedPreferences
  static Future<void> _loadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _verificationId = prefs.getString('firebase_verification_id') ?? '';
      _isCodeSent = prefs.getBool('firebase_is_code_sent') ?? false;
      _currentPhone = prefs.getString('firebase_current_phone');
      
    } catch (e) {
    }
  }
  
  // Save state to SharedPreferences
  static Future<void> _saveState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('firebase_verification_id', _verificationId);
      await prefs.setBool('firebase_is_code_sent', _isCodeSent);
      if (_currentPhone != null) {
        await prefs.setString('firebase_current_phone', _currentPhone!);
      }
      
    } catch (e) {
    }
  }
  
  // Clear all state
  static Future<void> _clearState() async {
    _verificationId = '';
    _isCodeSent = false;
    _currentPhone = null;
    
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('firebase_verification_id');
      await prefs.remove('firebase_is_code_sent');
      await prefs.remove('firebase_current_phone');
      await prefs.remove('firebase_force_resending_token');
      
    } catch (e) {
    }
  }
  
  /// Sends Firebase phone OTP.
  /// [onAutoVerified] fires when Android SMS auto-retrieval signs the user in
  /// (no manual code entry needed).
  static Future<void> sendOTP({
    required String phoneNumber,
    void Function(PhoneAuthCredential credential)? onAutoVerified,
  }) async {
    try {
      await _clearState();

      String formattedPhone = _formatPhoneNumber(phoneNumber);
      _currentPhone = phoneNumber;

      Completer<void> completer = Completer<void>();

      final prefs = await SharedPreferences.getInstance();
      final savedToken = prefs.getInt('firebase_force_resending_token');

      await _auth.verifyPhoneNumber(
        phoneNumber: formattedPhone,
        verificationCompleted: (credential) async {
          try {
            await _auth.signInWithCredential(credential);
            await _clearState();
            onAutoVerified?.call(credential);
          } catch (_) {}

          if (!completer.isCompleted) {
            completer.complete();
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          _clearState();

          if (!completer.isCompleted) {
            completer.completeError(e);
          }
        },
        codeSent: (verificationId, resendToken) async {
          _verificationId = verificationId;
          _isCodeSent = true;

          if (resendToken != null) {
            await prefs.setInt('firebase_force_resending_token', resendToken);
          }

          await _saveState();

          if (!completer.isCompleted) {
            completer.complete();
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
          _isCodeSent = true;
          _saveState();

          if (!completer.isCompleted) {
            completer.complete();
          }
        },
        timeout: const Duration(seconds: 120),
        forceResendingToken: savedToken,
      );

      await completer.future.timeout(
        const Duration(seconds: 130),
        onTimeout: () {
          if (!completer.isCompleted) {
            completer.complete();
          }
          return;
        },
      );
    } catch (e) {
      await _clearState();

      if (e is FirebaseAuthException) {
        rethrow;
      }
      rethrow;
    }
  }
  
  // Check if error is Play Integrity related
  static bool _isPlayIntegrityError(FirebaseAuthException e) {
    final message = e.message?.toLowerCase() ?? '';
    final code = e.code.toLowerCase();
    
    return message.contains('playintegrity') ||
           message.contains('play integrity') ||
           message.contains('play store') ||
           message.contains('app not recognized') ||
           message.contains('invalid playintegrity token') ||
           code.contains('17499') ||
           code.contains('18002');
  }
  
  /// After Maileroo verifies the SMS, the backend mints a Firebase custom token.
  static Future<UserCredential> signInWithCustomToken(String token) async {
    final userCredential = await _auth.signInWithCustomToken(token);
    await _clearState();
    return userCredential;
  }

  /// Drop leftover anonymous sessions from older builds.
  static Future<void> clearAnonymousSessionIfAny() async {
    try {
      final current = _auth.currentUser;
      if (current != null && current.isAnonymous) {
        await _auth.signOut();
      }
    } catch (_) {}
  }

  static String? _alignedUid;
  static Future<bool>? _ensuring;

  /// Drop the remembered Firebase user so the next chat open checks again.
  static void forgetAlignedUser() {
    _alignedUid = null;
  }

  /// RTDB / chat auth for logged-in app users (JWT).
  /// Never uses anonymous. Signs in with the custom token for this account.
  /// A leftover Firebase user from the other account is signed out first.
  static Future<bool> ensureSignedInForAppUser() {
    final current = _auth.currentUser;
    if (current != null &&
        !current.isAnonymous &&
        _alignedUid != null &&
        current.uid == _alignedUid) {
      return Future<bool>.value(true);
    }
    final run = _ensuring ??= _signInAsAppUser();
    return run.whenComplete(() {
      if (identical(_ensuring, run)) _ensuring = null;
    });
  }

  static Future<bool> _signInAsAppUser() async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.post('/firebase/custom-token');
      final data = res.data;
      if (data is! Map || data['success'] != true) return false;
      final inner = data['data'];
      if (inner is! Map) return false;

      final token = inner['token']?.toString().trim() ?? '';
      final expectedUid = inner['firebase_uid']?.toString().trim() ?? '';
      if (token.isEmpty || expectedUid.isEmpty) return false;

      final current = _auth.currentUser;
      if (current != null &&
          !current.isAnonymous &&
          current.uid == expectedUid) {
        _alignedUid = expectedUid;
        return true;
      }

      if (current != null) {
        await _auth.signOut();
      }

      await _auth.signInWithCustomToken(token);
      final ok = _auth.currentUser?.uid == expectedUid;
      _alignedUid = ok ? expectedUid : null;
      return ok;
    } catch (_) {
      _alignedUid = null;
      return false;
    }
  }

  // Verify OTP - SIMPLIFIED AND FIXED
  static Future<UserCredential> verifyOTP(String smsCode) async {
    try {
      // Load current state
      await _loadState();
      
    
      
      // CRITICAL: Check if we have verification ID
      if (_verificationId.isEmpty) {
        throw Exception('error.unknown');
      }
      
      if (!_isCodeSent) {
        throw Exception('error.unknown');
      }
      
      // Create credential
      PhoneAuthCredential credential = PhoneAuthProvider.credential(
        verificationId: _verificationId,
        smsCode: smsCode,
      );
      
      
      // Sign in with credential
      final userCredential = await _auth.signInWithCredential(credential);
     
      
      // Clear state after successful verification
      await _clearState();
      
      return userCredential;
      
    } on FirebaseAuthException catch (e) {
      
      // Clear state on session expired
      if (e.code == 'session-expired' || 
          e.code == 'second-factor-required' ||
          e.code == 'invalid-verification-id') {
        await _clearState();
      }
      
      rethrow;
      
    } catch (e) {
    
      
      // Clear state on session errors
      if (e.toString().contains('second-factor') || 
          e.toString().contains('session expired') ||
          e.toString().contains('session_expired')) {
        await _clearState();
        throw Exception('error.unknown');
      }
      
      throw Exception('error.unknown');
    }
  }
  
  static Future<void> resendOTP(
    String phoneNumber, {
    void Function(PhoneAuthCredential credential)? onAutoVerified,
  }) async {
    try {
      String formattedPhone = _formatPhoneNumber(phoneNumber);
      _currentPhone = phoneNumber;

      Completer<void> completer = Completer<void>();

      final prefs = await SharedPreferences.getInstance();
      final savedToken = prefs.getInt('firebase_force_resending_token');

      await _auth.verifyPhoneNumber(
        phoneNumber: formattedPhone,
        verificationCompleted: (credential) async {
          try {
            await _auth.signInWithCredential(credential);
            await _clearState();
            onAutoVerified?.call(credential);
          } catch (_) {}

          if (!completer.isCompleted) {
            completer.complete();
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          _clearState();

          if (!completer.isCompleted) {
            completer.completeError(e);
          }
        },
        codeSent: (verificationId, resendToken) async {
          _verificationId = verificationId;
          _isCodeSent = true;

          if (resendToken != null) {
            await prefs.setInt('firebase_force_resending_token', resendToken);
          }

          await _saveState();

          if (!completer.isCompleted) {
            completer.complete();
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
          _isCodeSent = true;
          _saveState();

          if (!completer.isCompleted) {
            completer.complete();
          }
        },
        timeout: const Duration(seconds: 120),
        forceResendingToken: savedToken,
      );

      await completer.future.timeout(
        const Duration(seconds: 130),
        onTimeout: () {
          if (!completer.isCompleted) {
            completer.complete();
          }
          return;
        },
      );
    } catch (e) {
      await _clearState();

      if (e is FirebaseAuthException) {
        rethrow;
      }
      rethrow;
    }
  }
  
  // Public clear data method
  static Future<void> clearData() async {
    await _clearState();
  }
  
  // Get Firebase UID
  static String? getFirebaseUid() => _auth.currentUser?.uid;
  
  // Get current user
  static User? getCurrentUser() => _auth.currentUser;
  
  // Check if verification is in progress
  static Future<bool> isVerificationInProgress() async {
    await _loadState();
    return _isCodeSent && _verificationId.isNotEmpty;
  }
  
  // Sign out of Firebase and forget which account this process aligned.
  static Future<void> signOut() async {
    _alignedUid = null;
    _ensuring = null;
    try {
      await _auth.signOut();
    } catch (_) {}
    await _clearState();
  }

  // Format phone number
  static String _formatPhoneNumber(String phone) {
    // Remove all non-digits
    String digits = phone.replaceAll(RegExp(r'[^\d]'), '');
    
    // Format for Morocco
    if (digits.startsWith('0') && digits.length == 10) {
      return '+212${digits.substring(1)}';
    } else if (digits.length == 9) {
      return '+212$digits';
    } else if (digits.startsWith('212') && digits.length == 12) {
      return '+$digits';
    } else if (digits.startsWith('+212')) {
      return digits; // Already formatted
    } else {
      return '+212$digits'; // Default
    }
  }
  
  // Get Firebase error key for translation
  static String getFirebaseErrorKey(FirebaseAuthException e) {
    
    // Check for Play Integrity error first
    if (_isPlayIntegrityError(e)) {
      return 'firebase.integrity.play_integrity_failed';
    }
    
    switch (e.code) {
      // Rate limiting errors
      case 'too-many-requests':
      case '17010':
        return 'firebase.rate_limit.too_many_requests';
      
      case 'quota-exceeded':
        return 'firebase.rate_limit.quota_exceeded';
      
      // Phone number errors
      case 'invalid-phone-number':
        return 'firebase.phone.invalid_number';
      
      // Verification code errors
      case 'invalid-verification-code':
        return 'firebase.verification.invalid_code';
      
      case 'session-expired':
        return 'firebase.verification.session_expired';
      
      case 'invalid-verification-id':
        return 'firebase.verification.invalid_id';
      
      // Security/CAPTCHA errors
      case 'missing-client-identifier':
      case 'app-not-authorized':
      case 'captcha-check-failed':
        return 'firebase.security.captcha_failed';
      
      case 'app-verification-user-interaction-failure':
      case 'ERROR_INVALID_CAPTCHA_SOLUTION':
        return 'firebase.security.user_interaction_required';
      
      // Network errors
      case 'network-request-failed':
        return 'firebase.network.request_failed';
      
      case 'internal-error':
        return 'firebase.network.internal_error';
      
      // Configuration errors
      case 'project-not-found':
      case 'api-key-not-valid':
        return 'firebase.config.invalid_configuration';
      
      // Session timeout errors
      case 'second-factor-required':
      case 'sms-retriever-timeout':
        return 'firebase.verification.timeout';
      
      // Unknown errors with Play Integrity check
      case 'unknown':
        if (e.message?.contains('17499') == true || 
            e.message?.contains('18002') == true) {
          return 'firebase.integrity.play_integrity_failed';
        }
        return 'firebase.unknown';
      
      default:
        return 'firebase.general';
    }
  }
  
  // Extract error key from any exception
  static String extractErrorKey(dynamic error) {
    
    if (error is FirebaseAuthException) {
      return getFirebaseErrorKey(error);
    }
    
    final errorString = error.toString().toLowerCase();
    
    // Check for Play Integrity errors
    if (errorString.contains('playintegrity') || 
        errorString.contains('play integrity') ||
        errorString.contains('17499') ||
        errorString.contains('18002') ||
        errorString.contains('app not recognized')) {
      return 'firebase.integrity.play_integrity_failed';
    }
    
    // Check for rate limiting
    if (errorString.contains('too-many-requests') || errorString.contains('17010')) {
      return 'firebase.rate_limit.too_many_requests';
    }
    
    if (errorString.contains('quota-exceeded')) {
      return 'firebase.rate_limit.quota_exceeded';
    }
    
    // Check for verification errors
    if (errorString.contains('invalid-verification')) {
      return 'firebase.verification.invalid_code';
    }
    
    if (errorString.contains('session-expired') || 
        errorString.contains('session expired') ||
        errorString.contains('session_expired')) {
      return 'firebase.verification.session_expired';
    }
    
    if (errorString.contains('code_not_sent')) {
      return 'firebase.verification.code_not_sent';
    }
    
    // Check for security errors
    if (errorString.contains('missing-client-identifier') || 
        errorString.contains('captcha-check-failed') ||
        errorString.contains('user-interaction-failure')) {
      return 'firebase.security.captcha_failed';
    }
    
    // Check for network errors
    if (errorString.contains('network')) {
      return 'firebase.network.request_failed';
    }
    
    // Check for blocking
    if (errorString.contains('blocked')) {
      return 'firebase.rate_limit.device_blocked';
    }
    
    // Check for send/resend failures
    if (errorString.contains('send_otp_failed')) {
      return 'firebase.send_otp_failed';
    }
    
    if (errorString.contains('resend_failed')) {
      return 'firebase.resend_failed';
    }
    
    if (errorString.contains('verification_failed')) {
      return 'firebase.verification_failed';
    }
    
    return 'firebase.general';
  }
}