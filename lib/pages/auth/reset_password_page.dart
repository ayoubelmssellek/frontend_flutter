import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/pages/auth/login_page.dart';

class ResetPasswordPage extends ConsumerStatefulWidget {
  final int userId;

  const ResetPasswordPage({super.key, required this.userId});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _slideAnimation = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
        .animate(CurvedAnimation(parent: _animationController, curve: Curves.easeOut));

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // ✅ PROPER: Smart password validation that balances security with usability
  String? _validatePassword(String? password) {
    if (password == null || password.isEmpty) {
      return 'common.password_required'.tr();
    }
    
    // Only check minimum length
    if (password.length < 8) {
      return 'common.password_min_length'.tr();
    }
    
  // ✅ FIXED: Block obvious malicious code patterns
final maliciousPatterns = [
  RegExp(r'<script\b[^>]*>', caseSensitive: false), // <script> tags
  RegExp(r'javascript:', caseSensitive: false),     // javascript: protocol
  RegExp(r'data:', caseSensitive: false),           // data: protocol
  RegExp(r'vbscript:', caseSensitive: false),       // vbscript: protocol
RegExp("on\\w+\\s*=\\s*[\"'][^\"']*[\"']", caseSensitive: false)  
]; // Inline event handlers like onerror=, onload=
for (final pattern in maliciousPatterns) {
  if (pattern.hasMatch(password)) {
    return 'common.password_invalid_pattern'.tr();
  }
}
    
    // ✅ Smart SQL pattern detection
    // Only flag if the pattern looks like a SQL injection attempt, not just if it contains the word
    final sqlPatterns = [
      RegExp(r'\bSELECT\s+\*', caseSensitive: false),          // SELECT *
      RegExp(r'\bINSERT\s+INTO', caseSensitive: false),       // INSERT INTO
      RegExp(r'\bUPDATE\s+\w+\s+SET', caseSensitive: false),  // UPDATE table SET
      RegExp(r'\bDELETE\s+FROM', caseSensitive: false),       // DELETE FROM
      RegExp(r'\bDROP\s+TABLE', caseSensitive: false),        // DROP TABLE
      RegExp(r'\bUNION\s+SELECT', caseSensitive: false),      // UNION SELECT
      RegExp(r'OR\s+1\s*=\s*1', caseSensitive: false),        // OR 1=1
      RegExp(r'--\s*$'),                                      // SQL comment at end
      RegExp(r';.*--'),                                       // Multiple statements with comment
      RegExp(r';.*SELECT', caseSensitive: false),             // Multiple statements
      RegExp(r"'\s*OR\s*'", caseSensitive: false),            // ' OR ' pattern
      RegExp(r'"\s*OR\s*"', caseSensitive: false),            // " OR " pattern
    ];
    
    for (final pattern in sqlPatterns) {
      if (pattern.hasMatch(password)) {
        return 'common.password_invalid_sql_pattern'.tr();
      }
    }
    
    // ✅ Allow single quotes, double quotes, semicolons as regular characters
    // Only flag if they're part of a dangerous pattern
    
    return null;
  }

  Future<void> _resetPassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // ✅ Send password exactly as user typed it
      final result = await ref.read(resetPasswordProvider({
        'user_id': widget.userId.toString(),
        'new_password': _passwordController.text,
        'new_password_confirmation': _confirmPasswordController.text,
      }).future);

      // Step 1: Handle ERROR response
      if (result['success'] != true) {
        final errorKey = ErrorMapper.extractMessageKey(result);
        
        // Check for token errors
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

      // Step 2: Handle SUCCESS response
      final messageKey = ErrorMapper.extractMessageKey(result);
      if (messageKey != null && mounted) {
        MessageHandler.showMessage(context, messageKey);
      }
      
      // Small delay to show message
      await Future.delayed(const Duration(milliseconds: 500));
      
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      }
      
    } on DioException catch (e) {
      if (mounted) {
        final errorKey = ErrorMapper.handleDioError(e);
        MessageHandler.showMessage(context, errorKey);
      }
      
    } catch (e) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.unknown');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
  
  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.grey.shade50,
      prefixIcon: Icon(icon, color: Colors.grey.shade500),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.deepOrange),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.deepOrange),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "common.reset_password".tr(),
          style: TextStyle(
            color: Colors.grey.shade800,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: SlideTransition(
          position: _slideAnimation,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 40),
                      Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.1),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.green.withOpacity(0.3),
                            width: 2,
                          ),
                        ),
                        child: const Icon(Icons.security, size: 40, color: Colors.green),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        "common.new_password".tr(),
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.grey.shade900),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "common.new_password_description".tr(),
                        style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 32),

                      // New Password
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: _inputDecoration("common.new_password".tr(), Icons.lock).copyWith(
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword ? Icons.visibility : Icons.visibility_off,
                              color: Colors.grey.shade500,
                            ),
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                        validator: _validatePassword,
                      ),
                      const SizedBox(height: 20),

                      // Confirm Password
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _obscureConfirmPassword,
                        decoration: _inputDecoration("common.confirm_password".tr(), Icons.lock_outline).copyWith(
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirmPassword ? Icons.visibility : Icons.visibility_off,
                              color: Colors.grey.shade500,
                            ),
                            onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                          ),
                        ),
                        validator: (val) => val != _passwordController.text 
                            ? "common.password_confirmation_not_match".tr() 
                            : null,
                      ),
                      const SizedBox(height: 40),

                      // Submit Button
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.deepOrange,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          onPressed: _isLoading ? null : _resetPassword,
                          child: _isLoading
                              ? const CircularProgressIndicator(color: Colors.white)
                              : const Text("common.save", style: TextStyle(fontSize: 18)).tr(),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}