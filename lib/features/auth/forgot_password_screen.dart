import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/auth_service.dart';

/// Three-step Forgot Password flow:
///   1. Enter email → sends OTP via backend
///   2. Enter 6-digit OTP → verifies it
///   3. Enter new password → resets it
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

enum _Step { email, otp, newPassword }

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  _Step _currentStep = _Step.email;
  bool _isLoading = false;
  String? _error;

  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _sendOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Please enter your email address');
      return;
    }

    setState(() { _isLoading = true; _error = null; });
    final authNotifier = ref.read(authProvider.notifier);
    final success = await authNotifier.forgotPassword(email);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      setState(() => _currentStep = _Step.otp);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.mark_email_read_outlined, color: Colors.white),
              SizedBox(width: 8),
              Expanded(child: Text('OTP sent to your email')),
            ],
          ),
          backgroundColor: const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    } else {
      setState(() => _error = ref.read(authProvider).error ?? 'Failed to send OTP');
    }
  }

  void _verifyOtp() async {
    final code = _otpController.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Please enter the 6-digit code');
      return;
    }

    setState(() { _isLoading = true; _error = null; });
    final authNotifier = ref.read(authProvider.notifier);
    final success = await authNotifier.verifyOtp(_emailController.text.trim(), code);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      setState(() => _currentStep = _Step.newPassword);
    } else {
      setState(() => _error = ref.read(authProvider).error ?? 'Invalid or expired code');
    }
  }

  void _resetPassword() async {
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (newPassword.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters');
      return;
    }
    if (newPassword != confirmPassword) {
      setState(() => _error = 'Passwords do not match');
      return;
    }

    setState(() { _isLoading = true; _error = null; });
    final authNotifier = ref.read(authProvider.notifier);
    final success = await authNotifier.resetPassword(
      _emailController.text.trim(),
      _otpController.text.trim(),
      newPassword,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.check_circle_outline, color: Colors.white),
              SizedBox(width: 8),
              Expanded(child: Text('Password reset successfully! Please sign in.')),
            ],
          ),
          backgroundColor: const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      context.go('/login');
    } else {
      setState(() => _error = ref.read(authProvider).error ?? 'Failed to reset password');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFBFE),
      body: Stack(
        children: [
          _buildBackgroundBlobs(),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 40),

                          // Back button
                          GestureDetector(
                            onTap: () => context.go('/login'),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: const Icon(Icons.arrow_back_rounded, color: Color(0xFF1B2A47), size: 20),
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Step indicator
                          _buildStepIndicator(),

                          const SizedBox(height: 24),

                          // Header
                          Text(
                            _stepTitle,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF1B2A47),
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _stepSubtitle,
                            style: const TextStyle(
                              fontSize: 15,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),

                          const SizedBox(height: 32),

                          // Error message
                          if (_error != null) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF1F2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFFECDD3)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline, color: Color(0xFFC32A1F), size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _error!,
                                      style: const TextStyle(color: Color(0xFFC32A1F), fontSize: 13, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Step content
                          _buildStepContent(),

                          const SizedBox(height: 32),

                          // Action button
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _currentAction,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFC32A1F),
                                foregroundColor: Colors.white,
                                elevation: 8,
                                shadowColor: const Color(0xFFC32A1F).withValues(alpha: 0.4),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                disabledBackgroundColor: const Color(0xFFC32A1F).withValues(alpha: 0.6),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                                    )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(_buttonLabel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                        const SizedBox(width: 8),
                                        const Icon(Icons.arrow_forward_rounded, size: 20),
                                      ],
                                    ),
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Resend OTP link (only on OTP step)
                          if (_currentStep == _Step.otp)
                            Center(
                              child: GestureDetector(
                                onTap: _isLoading ? null : _sendOtp,
                                child: const Text(
                                  'Didn\'t receive the code? Resend',
                                  style: TextStyle(
                                    color: Color(0xFFC32A1F),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),

                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String get _stepTitle {
    switch (_currentStep) {
      case _Step.email:
        return 'Forgot Password';
      case _Step.otp:
        return 'Verify Code';
      case _Step.newPassword:
        return 'New Password';
    }
  }

  String get _stepSubtitle {
    switch (_currentStep) {
      case _Step.email:
        return 'Enter your email and we\'ll send you a reset code';
      case _Step.otp:
        return 'Enter the 6-digit code sent to ${_emailController.text.trim()}';
      case _Step.newPassword:
        return 'Create a new password for your account';
    }
  }

  String get _buttonLabel {
    switch (_currentStep) {
      case _Step.email:
        return 'Send Reset Code';
      case _Step.otp:
        return 'Verify Code';
      case _Step.newPassword:
        return 'Reset Password';
    }
  }

  VoidCallback get _currentAction {
    switch (_currentStep) {
      case _Step.email:
        return _sendOtp;
      case _Step.otp:
        return _verifyOtp;
      case _Step.newPassword:
        return _resetPassword;
    }
  }

  Widget _buildStepIndicator() {
    final steps = ['Email', 'Verify', 'Reset'];
    final currentIndex = _currentStep.index;

    return Row(
      children: List.generate(steps.length * 2 - 1, (index) {
        if (index.isOdd) {
          // Connector line
          final stepIndex = index ~/ 2;
          return Expanded(
            child: Container(
              height: 2,
              color: stepIndex < currentIndex ? const Color(0xFFC32A1F) : const Color(0xFFE2E8F0),
            ),
          );
        }

        final stepIndex = index ~/ 2;
        final isActive = stepIndex <= currentIndex;
        final isCurrent = stepIndex == currentIndex;

        return Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isActive ? const Color(0xFFC32A1F) : const Color(0xFFF1F5F9),
            border: isCurrent
                ? Border.all(color: const Color(0xFFC32A1F).withValues(alpha: 0.3), width: 3)
                : null,
          ),
          child: Center(
            child: stepIndex < currentIndex
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 16)
                : Text(
                    '${stepIndex + 1}',
                    style: TextStyle(
                      color: isActive ? Colors.white : const Color(0xFF94A3B8),
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
          ),
        );
      }),
    );
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case _Step.email:
        return _buildTextField(
          controller: _emailController,
          hint: 'Email Address',
          icon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
        );
      case _Step.otp:
        return _buildTextField(
          controller: _otpController,
          hint: '6-digit code',
          icon: Icons.pin_outlined,
          keyboardType: TextInputType.number,
          maxLength: 6,
        );
      case _Step.newPassword:
        return Column(
          children: [
            _buildTextField(
              controller: _newPasswordController,
              hint: 'New Password (min 8 characters)',
              icon: Icons.lock_outline_rounded,
              obscure: _obscureNewPassword,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureNewPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: const Color(0xFF94A3B8),
                ),
                onPressed: () => setState(() => _obscureNewPassword = !_obscureNewPassword),
              ),
            ),
            const SizedBox(height: 16),
            _buildTextField(
              controller: _confirmPasswordController,
              hint: 'Confirm New Password',
              icon: Icons.lock_outline_rounded,
              obscure: _obscureConfirmPassword,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirmPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: const Color(0xFF94A3B8),
                ),
                onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    bool obscure = false,
    Widget? suffixIcon,
    int? maxLength,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      maxLength: maxLength,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Color(0xFF1B2A47)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
        prefixIcon: Icon(icon, color: const Color(0xFF64748B)),
        suffixIcon: suffixIcon,
        counterText: '',
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFC32A1F), width: 2),
        ),
      ),
    );
  }

  Widget _buildBackgroundBlobs() {
    return Stack(
      children: [
        Positioned(
          top: -100,
          left: -50,
          child: Container(
            width: 300,
            height: 300,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  const Color(0xFFFFE4E6).withValues(alpha: 0.8),
                  const Color(0xFFFFE4E6).withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -150,
          right: -100,
          child: Container(
            width: 400,
            height: 400,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  const Color(0xFFE0E7FF).withValues(alpha: 0.7),
                  const Color(0xFFE0E7FF).withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
