import 'package:dio/dio.dart';
import 'dio_client.dart';

class LoginResult {
  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final Map<String, dynamic> user;

  LoginResult({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    required this.user,
  });
}

class AuthApi {
  final Dio _dio = DioClient.instance.dio;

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
      expiresIn: data['expiresIn'] as int? ?? 3600,
      user: data['user'] as Map<String, dynamic>,
    );
  }

  Future<Map<String, dynamic>> me() async {
    final response = await _dio.get('/auth/me');
    return (response.data['data'] ?? response.data) as Map<String, dynamic>;
  }

  Future<void> forgotPassword(String email) async {
    await _dio.post('/auth/forgot-password', data: {'email': email});
  }

  Future<void> resetPassword(String token, String newPassword) async {
    await _dio.post('/auth/reset-password',
        data: {'token': token, 'newPassword': newPassword});
  }

  Future<void> logout() async {
    try {
      await _dio.post('/auth/logout');
    } catch (_) {
      // Best-effort — local tokens are cleared regardless by the caller.
    }
  }
}
