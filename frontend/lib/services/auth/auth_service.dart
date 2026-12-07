// GUIDE: Calls the backend for login, sign up and password changes.
// TAGALOG: Tumatawag sa backend para sa login, sign up at password.

import 'dart:convert';

import 'package:http/http.dart' as http;
import '../../utils/session_manager.dart';

class AuthService {
  const AuthService._();

  static const String baseUrl = String.fromEnvironment(
    'BACKEND_BASE_URL',
    defaultValue: 'http://10.0.2.2:5000',
  );

  static const Map<String, String> _jsonHeaders = <String, String>{
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  // ==========================
  // Register Local User
  // ==========================

  // POST /register
  static Future<http.Response> registerUser({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
    required String role,
  }) {
    final Uri url = Uri.parse('$baseUrl/api/auth/register');

    return http.post(
      url,
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
        'role': role.trim(),
      }),
    );
  }

  // ==========================
  // Login Local User
  // ==========================

  // POST /login
  static Future<http.Response> loginUser({
    required String email,
    required String password,
  }) {
    final Uri url = Uri.parse('$baseUrl/api/auth/login');

    return http.post(
      url,
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'email': email.trim().toLowerCase(),
        'password': password,
      }),
    );
  }

  // ==========================
  // Request Password Reset
  // ==========================

  // POST /forgot-password (sends code / nagpapadala ng code)
  static Future<http.Response> requestPasswordReset({required String email}) {
    final Uri url = Uri.parse('$baseUrl/api/auth/forgot-password');

    return http.post(
      url,
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{'email': email.trim().toLowerCase()}),
    );
  }

  // ==========================
  // Reset Password
  // ==========================

  // POST /reset-password
  static Future<http.Response> resetPassword({
    required String email,
    required String resetCode,
    required String newPassword,
  }) {
    final Uri url = Uri.parse('$baseUrl/api/auth/reset-password');

    return http.post(
      url,
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'email': email.trim().toLowerCase(),
        'reset_code': resetCode.trim(),
        'new_password': newPassword,
      }),
    );
  }

  // ==========================
  // Change Password
  // ==========================

  // PATCH /password (needs token / kailangan ng token)
  static Future<http.Response> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final String? accessToken = await SessionManager.getAccessToken();

    if (accessToken == null) {
      throw StateError('Your session is unavailable. Please sign in again.');
    }

    final Uri url = Uri.parse('$baseUrl/api/auth/password');

    return http.patch(
      url,
      headers: <String, String>{
        ..._jsonHeaders,
        'Authorization': 'Bearer $accessToken',
      },
      body: jsonEncode(<String, dynamic>{
        'current_password': currentPassword,
        'new_password': newPassword,
      }),
    );
  }

  // ==========================
  // Register With Google
  // ==========================

  // POST /google/register
  static Future<http.Response> registerWithGoogle({
    required String idToken,
    required String role,
  }) {
    final Uri url = Uri.parse('$baseUrl/api/auth/google/register');

    return http.post(
      url,
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{
        'id_token': idToken.trim(),
        'role': role.trim(),
      }),
    );
  }

  // ==========================
  // Sign In With Google
  // ==========================

  // POST /google/login
  static Future<http.Response> loginWithGoogle({required String idToken}) {
    final Uri url = Uri.parse('$baseUrl/api/auth/google/login');

    return http.post(
      url,
      headers: _jsonHeaders,
      body: jsonEncode(<String, dynamic>{'id_token': idToken.trim()}),
    );
  }
}
