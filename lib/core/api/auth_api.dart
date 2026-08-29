import 'package:dio/dio.dart';
import 'dio_client.dart';

/// Result of a successful `/auth/login` call.
class LoginResult {
  final String accessToken;
  final String refreshToken;
  // Backend sends this as a jsonwebtoken-style duration string (e.g. "3600s"),
  // not a number — see src/modules/config/configuration.ts (JWT_EXPIRATION).
  // Not currently parsed/used: the app relies on JwtDecoder.isExpired(token)
  // on the access token itself rather than this field.
  final String? expiresIn;
  final Map<String, dynamic> user;

  LoginResult({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    required this.user,
  });
}

/// Client for the `/auth/*` endpoints — login, session, and password reset.
class AuthApi {
  final Dio _dio = DioClient.instance.dio;

  /// POSTs credentials to `/auth/login`. Passes `skipAuth` so [DioClient]'s
  /// request interceptor doesn't attach a (nonexistent) bearer token to
  /// this call. Callers are responsible for persisting the returned tokens
  /// via [StorageService].
  Future<LoginResult> login(String email, String password) async {
    final response = await _dio.post(
      '/auth/login',
      data: {'email': email, 'password': password},
      options: Options(extra: {'skipAuth': true}),
    );
    final data = response.data['data'] as Map<String, dynamic>;
    return LoginResult(
      accessToken: data['accessToken'] as String,
      refreshToken: data['refreshToken'] as String,
      expiresIn: data['expiresIn'] as String?,
      user: data['user'] as Map<String, dynamic>,
    );
  }

  /// Fetches the current user's profile for the access token attached by
  /// [DioClient], used to hydrate auth state on app startup.
  Future<Map<String, dynamic>> me() async {
    final response = await _dio.get('/auth/me');
    return (response.data['data'] ?? response.data) as Map<String, dynamic>;
  }

  /// Triggers the backend to email a password-reset link/token to [email].
  Future<void> forgotPassword(String email) async {
    await _dio.post('/auth/forgot-password', data: {'email': email});
  }

  /// Completes a password reset using the token from the emailed link.
  Future<void> resetPassword(String token, String newPassword) async {
    await _dio.post('/auth/reset-password',
        data: {'token': token, 'newPassword': newPassword});
  }

  /// Tells the backend to invalidate the current session/refresh token.
  /// Best-effort: failures are swallowed since the caller clears local
  /// tokens regardless, so the user is logged out on this device either way.
  Future<void> logout() async {
    try {
      await _dio.post('/auth/logout');
    } catch (_) {
      // Best-effort — local tokens are cleared regardless by the caller.
    }
  }
}
