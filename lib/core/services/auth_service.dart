import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/environment.dart';
import '../routes/app_router.dart';

// User Model for Authentication State
class AppUser {
  final int id;
  final String email;
  final String? username;
  final String? firstName;
  final String? lastName;
  final String? role;
  final bool isVerified;
  final String? createdAt;
  final String? updatedAt;

  AppUser({
    required this.id,
    required this.email,
    this.username,
    this.firstName,
    this.lastName,
    this.role,
    this.isVerified = false,
    this.createdAt,
    this.updatedAt,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'],
      email: json['email'],
      username: json['username'],
      firstName: json['first_name'],
      lastName: json['last_name'],
      role: json['role'],
      isVerified: json['is_verified'] ?? false,
      createdAt: json['created_at'],
      updatedAt: json['updated_at'],
    );
  }
}

class AuthState {
  final AppUser? user;
  final bool isLoading;
  final String? error;

  AuthState({this.user, this.isLoading = false, this.error});

  AuthState copyWith({AppUser? user, bool? isLoading, String? error}) {
    return AuthState(
      user: user ?? this.user,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    // We run load user asynchronously without awaiting
    Future.microtask(() => _loadUser());
    return AuthState(isLoading: true); // Start in loading state during app launch
  }

  Future<void> _loadUser() async {
    final prefs = await SharedPreferences.getInstance();
    
    if (Environment.useMockMode) {
      if (prefs.getString('access_token') == 'mock_token') {
        state = state.copyWith(
          user: AppUser(id: 1, email: 'demo@example.com', firstName: 'Yowan Sharma', lastName: 'demo'),
          isLoading: false,
        );
      } else {
        state = state.copyWith(isLoading: false);
      }
      return;
    }

    final refreshTokenValue = prefs.getString('refresh_token');
    if (refreshTokenValue == null) {
      logout();
      return;
    }

    // Always attempt to refresh token on launch to ensure a valid session
    final refreshed = await refreshToken();
    
    if (refreshed) {
      final newToken = prefs.getString('access_token');
      if (newToken != null) {
        try {
          final response = await http.get(
            Uri.parse('${Environment.baseUrl}/auth/profile/'),
            headers: {'Authorization': 'Bearer $newToken'},
          );
          if (response.statusCode == 200) {
            final data = jsonDecode(response.body);
            state = state.copyWith(user: AppUser.fromJson(data), isLoading: false);
          } else {
            logout();
          }
        } catch (e) {
          print("Error loading user profile: $e");
          state = state.copyWith(isLoading: false);
          logout();
        }
      } else {
        logout();
      }
    } else {
      logout();
    }
  }

  Future<bool>? _pendingRefresh;
  Future<bool> refreshToken() {
    final existing = _pendingRefresh;
    if (existing != null) return existing;
    final pending = _refreshToken();
    _pendingRefresh = pending;
    return pending.whenComplete(() { _pendingRefresh = null; });
  }

  Future<bool> _refreshToken() async {
    final prefs = await SharedPreferences.getInstance();
    final refreshToken = prefs.getString('refresh_token');

    if (refreshToken == null) {
      return false;
    }

    try {
      final response = await http.post(
        Uri.parse('${Environment.baseUrl}/auth/token/refresh/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh': refreshToken}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Note: SimpleJWT returns access token, sometimes also a new refresh token
        await prefs.setString('access_token', data['access']);
        if (data.containsKey('refresh')) {
          await prefs.setString('refresh_token', data['refresh']);
        }
        return true;
      }
      return false;
    } catch (e) {
      print("Error refreshing token: $e");
      return false;
    }
  }

  Future<bool> login(String email, String password) async {
    state = state.copyWith(isLoading: true, error: null);
    
    if (Environment.useMockMode) {
      await Future.delayed(const Duration(milliseconds: 800));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('access_token', 'mock_token');
      state = state.copyWith(
        user: AppUser(id: 1, email: 'demo@example.com', firstName: 'Yowan Sharma', lastName: 'demo'),
        isLoading: false
      );
      return true;
    }

    try {
      final response = await http.post(
        Uri.parse('${Environment.baseUrl}/auth/login/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final user = AppUser.fromJson(data['user']);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('access_token', data['tokens']['access']);
        await prefs.setString('refresh_token', data['tokens']['refresh']);
        
        state = state.copyWith(user: user, isLoading: false);
        return true;
      } else {
        final data = jsonDecode(response.body);
        String errorMessage = 'Login failed';
        if (data is Map<String, dynamic>) {
          if (data.containsKey('detail')) {
            errorMessage = data['detail'].toString();
          } else if (data.isNotEmpty) {
            final firstVal = data.values.first;
            errorMessage = firstVal is List ? firstVal.first.toString() : firstVal.toString();
          }
        }
        state = state.copyWith(isLoading: false, error: errorMessage);
        return false;
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Network error. Please try again.');
      return false;
    }
  }

  /// Register a new doctor account.
  /// Backend: POST /api/auth/register/
  /// Accepts: email, password, password_confirm, first_name (optional), last_name (optional)
  /// Returns: { user: {...}, tokens: { access, refresh } }
  Future<bool> signup({
    required String email,
    required String password,
    String? firstName,
    String? lastName,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    
    if (Environment.useMockMode) {
      await Future.delayed(const Duration(milliseconds: 800));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('access_token', 'mock_token');
      state = state.copyWith(
        user: AppUser(id: 1, email: 'demo@example.com', firstName: 'Demo', lastName: 'User'),
        isLoading: false
      );
      return true;
    }

    try {
      final Map<String, dynamic> body = {
        'email': email,
        'password': password,
        'password_confirm': password,
      };
      if (firstName != null && firstName.isNotEmpty) body['first_name'] = firstName;
      if (lastName != null && lastName.isNotEmpty) body['last_name'] = lastName;

      final response = await http.post(
        Uri.parse('${Environment.baseUrl}/auth/register/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body);
        final user = AppUser.fromJson(data['user']);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('access_token', data['tokens']['access']);
        await prefs.setString('refresh_token', data['tokens']['refresh']);
        
        state = state.copyWith(user: user, isLoading: false);
        return true;
      } else {
        String errorMessage = 'Signup failed. Please check your details.';
        try {
          final data = jsonDecode(response.body);
          if (data is Map) {
            final errors = <String>[];
            data.forEach((key, value) {
              if (value is List && value.isNotEmpty) {
                errors.add(value.first.toString());
              } else if (value is String) {
                errors.add(value);
              }
            });
            if (errors.isNotEmpty) errorMessage = errors.join('\n');
          }
        } catch (_) {}
        
        state = state.copyWith(isLoading: false, error: errorMessage);
        return false;
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Network error. Please try again.');
      return false;
    }
  }

  /// Request a password reset OTP to be sent to the user's email.
  /// Backend: POST /api/auth/forgot-password/
  Future<bool> forgotPassword(String email) async {
    try {
      final response = await http.post(
        Uri.parse('${Environment.baseUrl}/auth/forgot-password/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        String errorMessage = 'Failed to send reset code.';
        try {
          final data = jsonDecode(response.body);
          if (data is Map) {
            final firstError = data.values.first;
            if (firstError is List && firstError.isNotEmpty) {
              errorMessage = firstError.first.toString();
            } else if (firstError is String) {
              errorMessage = firstError;
            }
          }
        } catch (_) {}
        state = state.copyWith(error: errorMessage);
        return false;
      }
    } catch (e) {
      state = state.copyWith(error: 'Network error. Please try again.');
      return false;
    }
  }

  /// Verify the OTP code sent to the user's email.
  /// Backend: POST /api/auth/verify-otp/
  Future<bool> verifyOtp(String email, String code) async {
    try {
      final response = await http.post(
        Uri.parse('${Environment.baseUrl}/auth/verify-otp/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'code': code}),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        String errorMessage = 'Invalid or expired code.';
        try {
          final data = jsonDecode(response.body);
          if (data['message'] != null) errorMessage = data['message'];
        } catch (_) {}
        state = state.copyWith(error: errorMessage);
        return false;
      }
    } catch (e) {
      state = state.copyWith(error: 'Network error. Please try again.');
      return false;
    }
  }

  /// Reset the user's password using the verified OTP code.
  /// Backend: POST /api/auth/reset-password/
  Future<bool> resetPassword(String email, String code, String newPassword) async {
    try {
      final response = await http.post(
        Uri.parse('${Environment.baseUrl}/auth/reset-password/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'code': code,
          'new_password': newPassword,
          'new_password_confirm': newPassword,
        }),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        String errorMessage = 'Failed to reset password.';
        try {
          final data = jsonDecode(response.body);
          if (data['message'] != null) errorMessage = data['message'];
        } catch (_) {}
        state = state.copyWith(error: errorMessage);
        return false;
      }
    } catch (e) {
      state = state.copyWith(error: 'Network error. Please try again.');
      return false;
    }
  }

  /// Update doctor profile.
  /// Backend: PUT /api/auth/profile/
  /// Writable fields: first_name, last_name (others are read-only)
  Future<bool> updateProfile({
    String? firstName,
    String? lastName,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    if (Environment.useMockMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (state.user != null) {
        state = state.copyWith(
          user: AppUser(
            id: state.user!.id,
            email: state.user!.email,
            username: state.user!.username,
            firstName: firstName ?? state.user!.firstName,
            lastName: lastName ?? state.user!.lastName,
            role: state.user!.role,
          ),
          isLoading: false,
        );
        return true;
      }
      state = state.copyWith(isLoading: false, error: 'User not logged in.');
      return false;
    }

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    
    if (token == null) {
      state = state.copyWith(isLoading: false, error: 'Not authenticated.');
      return false;
    }

    try {
      final Map<String, dynamic> body = {};
      if (firstName != null) body['first_name'] = firstName;
      if (lastName != null) body['last_name'] = lastName;

      final response = await http.put(
        Uri.parse('${Environment.baseUrl}/auth/profile/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        state = state.copyWith(user: AppUser.fromJson(data), isLoading: false);
        return true;
      } else {
        // Simple error handling
        state = state.copyWith(isLoading: false, error: 'Failed to update profile.');
        return false;
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Network error. Please try again.');
      return false;
    }
  }

  Future<bool> changePassword(String oldPassword, String newPassword) async {
    state = state.copyWith(isLoading: true, error: null);

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    
    if (token == null) {
      state = state.copyWith(isLoading: false, error: 'Not authenticated.');
      return false;
    }

    try {
      final response = await http.post(
        Uri.parse('${Environment.baseUrl}/auth/change-password/'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'old_password': oldPassword,
          'new_password': newPassword,
          'new_password_confirm': newPassword,
        }),
      );

      if (response.statusCode == 200) {
        state = state.copyWith(isLoading: false);
        return true;
      } else {
        String errorMessage = 'Failed to change password.';
        try {
          final data = jsonDecode(response.body);
          if (data is Map) {
            final firstError = data.values.first;
            if (firstError is List && firstError.isNotEmpty) {
              errorMessage = firstError.first.toString();
            } else if (firstError is String) {
              errorMessage = firstError;
            }
          }
        } catch (_) {}
        state = state.copyWith(isLoading: false, error: errorMessage);
        return false;
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Network error. Please try again.');
      return false;
    }
  }

  Future<bool> deleteAccount() async {
    state = state.copyWith(isLoading: true, error: null);

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    
    if (token == null) {
      state = state.copyWith(isLoading: false, error: 'Not authenticated.');
      return false;
    }

    try {
      final response = await http.delete(
        Uri.parse('${Environment.baseUrl}/auth/profile/'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        // Account deleted successfully, log out locally
        await logout();
        return true;
      } else {
        state = state.copyWith(isLoading: false, error: 'Failed to delete account.');
        return false;
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Network error. Please try again.');
      return false;
    }
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
    state = AuthState(isLoading: false);
    
    // Redirect to login page on logout
    try {
      router.go('/login');
    } catch (e) {
      print("Router not ready yet for logout redirect");
    }
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(() {
  return AuthNotifier();
});
