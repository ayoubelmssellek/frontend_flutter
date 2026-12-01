import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DriverAccessDeniedPage extends StatelessWidget {
  const DriverAccessDeniedPage({super.key});

  static const _secureStorage = FlutterSecureStorage();

  Future<void> _clearSessionAndReturnToLogin(BuildContext context) async {
    await _secureStorage.delete(key: 'token');
    await _secureStorage.delete(key: 'isLogged');
    await _secureStorage.delete(key: 'user_id');
    await _secureStorage.delete(key: 'userData');
    await _secureStorage.delete(key: 'user_role_hint');

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('current_user');

    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: const Color(0xFFC63232).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.delivery_dining,
                    color: Color(0xFFC63232),
                    size: 44,
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Driver app only',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'This app is only for delivery drivers. Please log in with a driver account.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.black54,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () => _clearSessionAndReturnToLogin(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC63232),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Use driver account',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
