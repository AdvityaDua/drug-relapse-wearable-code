import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/auth_service.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _login() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: const [
              Icon(Icons.error_outline, color: Colors.white),
              SizedBox(width: 8),
              Expanded(child: Text('Please enter both email and password')),
            ],
          ),
          backgroundColor: const Color(0xFFC32A1F),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    final authNotifier = ref.read(authProvider.notifier);
    final success = await authNotifier.login(email, password);

    if (success && mounted) {
      // Redirect to Patient Dashboard
      context.go('/patient_dashboard');
    } else if (mounted) {
      final error = ref.read(authProvider).error ?? 'Login failed';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(child: Text(error)),
            ],
          ),
          backgroundColor: const Color(0xFFC32A1F),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    // Auto-redirect if already logged in (e.g. from app launch auto-login)
    ref.listen(authProvider, (previous, next) {
      if (next.user != null && previous?.user == null) {
        context.go('/patient_dashboard');
      }
    });

    return Scaffold(
      backgroundColor: const Color(0xFFFAFBFE),
      body: Stack(
        children: [
          // Background Blobs
          _buildBackgroundBlobs(),
          
          SafeArea(
            child: authState.isLoading ? _buildSplashState() : _buildLoginState(),
          ),
        ],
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
                  const Color(0xFFFFE4E6).withValues(alpha: 0.8), // Soft pink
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
                  const Color(0xFFE0E7FF).withValues(alpha: 0.7), // Soft blue
                  const Color(0xFFE0E7FF).withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWaveBar({required double height, required Color color, double width = 8}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(width / 2),
      ),
    );
  }

  Widget _buildBranding() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Custom Waveform Logo
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _buildWaveBar(height: 20, color: const Color(0xFFEF4444)),
            const SizedBox(width: 4),
            _buildWaveBar(height: 45, color: const Color(0xFFDC2626)),
            const SizedBox(width: 4),
            _buildWaveBar(height: 30, color: const Color(0xFFEF4444)),
            const SizedBox(width: 4),
            _buildWaveBar(height: 60, color: const Color(0xFFB91C1C)),
            const SizedBox(width: 4),
            _buildWaveBar(height: 40, color: const Color(0xFFDC2626)),
            const SizedBox(width: 4),
            _buildWaveBar(height: 25, color: const Color(0xFFEF4444)),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'NUDGE',
          style: TextStyle(
            fontSize: 42,
            fontWeight: FontWeight.w900,
            color: Color(0xFFC32A1F),
            letterSpacing: 2.0,
            height: 1.0,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'SILENT SPEECH SOLUTIONS',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF64748B),
            letterSpacing: 3.5,
          ),
        ),
      ],
    );
  }

  Widget _buildFloatingBadge({
    required IconData icon, 
    required Color bgColor, 
    required Color iconColor,
    double padding = 12,
    double iconSize = 24,
  }) {
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(padding * 1.5),
        boxShadow: [
          BoxShadow(
            color: iconColor.withValues(alpha: 0.2),
            blurRadius: padding * 1.5,
            offset: Offset(0, padding / 2),
          ),
        ],
      ),
      child: Icon(icon, color: iconColor, size: iconSize),
    );
  }

  // ----------------------------------------------------
  // SPLASH STATE
  // ----------------------------------------------------

  Widget _buildSplashState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Spacer(flex: 3),
          _buildBranding(),
          const Spacer(flex: 2),
          _buildSplashIllustration(),
          const Spacer(flex: 2),
          const Text(
            'Technology for a',
            style: TextStyle(
              fontSize: 18,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          RichText(
            text: const TextSpan(
              text: 'More Inclusive ',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F172A),
              ),
              children: [
                TextSpan(
                  text: 'Tomorrow',
                  style: TextStyle(color: Color(0xFFC32A1F)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 80.0),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: const LinearProgressIndicator(
                    minHeight: 6,
                    backgroundColor: Color(0xFFE2E8F0),
                    color: Color(0xFFC32A1F),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Loading...',
                  style: TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(flex: 3),
          const Text(
            'Together Towards a More Vocal World',
            style: TextStyle(
              color: Color(0xFFCBD5E1),
              fontSize: 12,
              letterSpacing: 0.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSplashIllustration() {
    return SizedBox(
      height: 240,
      width: 240,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Background Halo
          Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.5),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.blue.withValues(alpha: 0.05),
                  blurRadius: 40,
                  spreadRadius: 20,
                ),
              ],
            ),
          ),

          // Central Wearable Band Representation
          Transform.rotate(
            angle: -0.25,
            child: Container(
              width: 85,
              height: 170,
              decoration: BoxDecoration(
                color: const Color(0xFF1E3A8A), // Dark blue band
                borderRadius: BorderRadius.circular(42),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF1E3A8A).withValues(alpha: 0.3),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.2),
                  width: 2,
                ),
              ),
              child: Center(
                child: Container(
                  width: 65,
                  height: 105,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A), // Screen
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white12, width: 1),
                  ),
                  child: const Center(
                    child: Icon(Icons.show_chart_rounded, color: Color(0xFF38BDF8), size: 36),
                  ),
                ),
              ),
            ),
          ),
          
          // Floating Badges
          Positioned(
            top: 20,
            left: 10,
            child: _buildFloatingBadge(
              icon: Icons.chat_bubble_outline_rounded,
              bgColor: const Color(0xFFFEE2E2),
              iconColor: const Color(0xFFEF4444),
            ),
          ),
          Positioned(
            top: 10,
            right: 20,
            child: _buildFloatingBadge(
              icon: Icons.monitor_heart_outlined,
              bgColor: const Color(0xFFE0E7FF),
              iconColor: const Color(0xFF3B82F6),
            ),
          ),
          Positioned(
            bottom: 40,
            left: 10,
            child: _buildFloatingBadge(
              icon: Icons.videocam_outlined,
              bgColor: const Color(0xFFF3E8FF),
              iconColor: const Color(0xFF8B5CF6),
            ),
          ),
          Positioned(
            bottom: 20,
            right: 10,
            child: _buildFloatingBadge(
              icon: Icons.bar_chart_rounded,
              bgColor: const Color(0xFFDCFCE7),
              iconColor: const Color(0xFF10B981),
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------
  // LOGIN STATE
  // ----------------------------------------------------

  Widget _buildLoginIllustration() {
    return SizedBox(
      height: 140,
      width: 140,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Background circle
          Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(
              color: const Color(0xFFFFE4E6).withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
          ),
          
          // Profile Head Shape
          const Positioned(
            right: 25,
            top: 25,
            child: Icon(
              Icons.person,
              size: 80,
              color: Color(0xFF93C5FD), // Soft blue head
            ),
          ),
          
          // Sound waves
          Positioned(
            left: 15,
            top: 60,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildWaveBar(height: 12, width: 4, color: const Color(0xFFBFDBFE)),
                const SizedBox(width: 3),
                _buildWaveBar(height: 24, width: 4, color: const Color(0xFF93C5FD)),
                const SizedBox(width: 3),
                _buildWaveBar(height: 16, width: 4, color: const Color(0xFFBFDBFE)),
              ],
            ),
          ),
          
          // Floating Badges
          Positioned(
            top: 0,
            right: 10,
            child: _buildFloatingBadge(
              icon: Icons.monitor_heart_outlined,
              bgColor: const Color(0xFFFEE2E2),
              iconColor: const Color(0xFFEF4444),
              padding: 8,
              iconSize: 18,
            ),
          ),
          Positioned(
            bottom: 20,
            right: -5,
            child: _buildFloatingBadge(
              icon: Icons.bar_chart_rounded,
              bgColor: const Color(0xFFF3E8FF),
              iconColor: const Color(0xFF8B5CF6),
              padding: 8,
              iconSize: 18,
            ),
          ),
          Positioned(
            top: 45,
            right: -15,
            child: _buildFloatingBadge(
              icon: Icons.videocam_outlined,
              bgColor: const Color(0xFFE0E7FF),
              iconColor: const Color(0xFF3B82F6),
              padding: 8,
              iconSize: 18,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginState() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top section (Logo and Illustration)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Logo scaled down using FittedBox to avoid layout overflow
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8.0, right: 16.0),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.topLeft,
                            child: _buildBranding(),
                          ),
                        ),
                      ),
                      
                      // Right-side Profile Illustration
                      _buildLoginIllustration(),
                    ],
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Welcome Text
                  RichText(
                    text: const TextSpan(
                      text: 'Welcome ',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                        letterSpacing: -0.5,
                      ),
                      children: [
                        TextSpan(
                          text: 'Back',
                          style: TextStyle(color: Color(0xFFC32A1F)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Sign in to continue to NUDGE',
                    style: TextStyle(
                      fontSize: 16,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  
                  const SizedBox(height: 40),
                  
                  // Form Card
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Email Address',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _emailController,
                          autofillHints: const [AutofillHints.email],
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            hintText: 'Enter your email address',
                            hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                            prefixIcon: const Icon(Icons.mail_outline_rounded, color: Color(0xFF64748B)),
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
                        ),
                        
                        const SizedBox(height: 24),
                        
                        const Text(
                          'Password',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _passwordController,
                          autofillHints: const [AutofillHints.password],
                          obscureText: _obscurePassword,
                          onSubmitted: (_) => _login(),
                          decoration: InputDecoration(
                            hintText: 'Enter your password',
                            hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                            prefixIcon: const Icon(Icons.lock_outline_rounded, color: Color(0xFF64748B)),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                color: const Color(0xFF94A3B8),
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                            ),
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
                        ),
                        
                        const SizedBox(height: 8),
                        
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              context.go('/forgot_password');
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFC32A1F),
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Forgot Password?',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                          ),
                        ),
                        
                        const SizedBox(height: 32),
                        
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _login,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFC32A1F),
                              foregroundColor: Colors.white,
                              elevation: 8,
                              shadowColor: const Color(0xFFC32A1F).withValues(alpha: 0.4),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Sign In',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward_rounded, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  const Spacer(),

                  // Sign Up link
                  Center(
                    child: GestureDetector(
                      onTap: () => context.go('/register'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: RichText(
                          text: const TextSpan(
                            text: 'Don\'t have an account? ',
                            style: TextStyle(color: Color(0xFF64748B), fontSize: 14, fontWeight: FontWeight.w500),
                            children: [
                              TextSpan(
                                text: 'Sign Up',
                                style: TextStyle(color: Color(0xFFC32A1F), fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'Building a More Inclusive Tomorrow',
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 12,
                          letterSpacing: 0.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
