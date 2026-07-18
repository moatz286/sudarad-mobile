import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import '../api/auth_api.dart';
import '../models/user.dart';
import '../services/push_notification_service.dart';
import '../services/storage_service.dart';
import '../api/dio_client.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final User? user;
  final bool technicianMode;
  final String? error;

  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.technicianMode = false,
    this.error,
  });

  AuthState copyWith({
    AuthStatus? status,
    User? user,
    bool? technicianMode,
    String? error,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      technicianMode: technicianMode ?? this.technicianMode,
      error: error,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState()) {
    DioClient.instance.onAuthFailure = () {
      state = const AuthState(status: AuthStatus.unauthenticated);
    };
  }

  final _authApi = AuthApi();

  Future<void> bootstrap() async {
    final token = await StorageService.instance.getAccessToken();
    if (token == null || JwtDecoder.isExpired(token)) {
      final refreshToken = await StorageService.instance.getRefreshToken();
      if (refreshToken == null) {
        state = const AuthState(status: AuthStatus.unauthenticated);
        return;
      }
    }

    try {
      final profile = await _authApi.me();
      state = AuthState(
        status: AuthStatus.authenticated,
        user: User.fromJson(profile),
        technicianMode: StorageService.instance.isTechnicianMode,
      );
      unawaited(PushNotificationService.instance.registerToken());
    } catch (_) {
      await StorageService.instance.clearTokens();
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> login(String email, String password) async {
    try {
      final result = await _authApi.login(email, password);
      await StorageService.instance.saveTokens(
        accessToken: result.accessToken,
        refreshToken: result.refreshToken,
      );
      state = AuthState(
        status: AuthStatus.authenticated,
        user: User.fromJson(result.user),
        technicianMode: StorageService.instance.isTechnicianMode,
      );
      unawaited(PushNotificationService.instance.registerToken());
    } catch (e) {
      // Broad catch (not just Exception) so a bug like a JSON-shape mismatch
      // surfaces as a normal login error instead of an unhandled Error that
      // bypasses this state update entirely.
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        error: _extractError(e),
      );
      rethrow;
    }
  }

  String _extractError(Object e) {
    final message = e.toString();
    if (message.contains('Invalid credentials') ||
        message.contains('401')) {
      return 'Incorrect email or password.';
    }
    if (message.contains('SocketException') ||
        message.contains('connection')) {
      return 'Cannot reach the server. Check your connection.';
    }
    return 'Login failed. Please try again.';
  }

  Future<void> logout() async {
    await PushNotificationService.instance.unregisterToken();
    await _authApi.logout();
    await StorageService.instance.clearTokens();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> setTechnicianMode(bool value) async {
    await StorageService.instance.setTechnicianMode(value);
    state = state.copyWith(technicianMode: value);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier();
});
