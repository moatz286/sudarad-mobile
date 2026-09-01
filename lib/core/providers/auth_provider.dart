import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import '../api/auth_api.dart';
import '../models/user.dart';
import '../services/push_notification_service.dart';
import '../services/storage_service.dart';
import '../api/dio_client.dart';

/// Coarse auth lifecycle state; `unknown` is the initial value before
/// [AuthNotifier.bootstrap] resolves, and drives the splash screen's
/// routing decision.
enum AuthStatus { unknown, authenticated, unauthenticated }

/// Current auth/session state: who's logged in (if anyone), and whether
/// this device is in local "technician mode".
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

/// Owns the app's auth session. Registers itself as [DioClient]'s
/// `onAuthFailure` callback so a failed token refresh anywhere in the app
/// (any 401'd request) immediately flips this to `unauthenticated`,
/// letting the router redirect to `/login`.
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState()) {
    DioClient.instance.onAuthFailure = () {
      state = const AuthState(status: AuthStatus.unauthenticated);
    };
  }

  final _authApi = AuthApi();

  /// Resolves initial auth state at app startup: if there's no stored
  /// access token (or it's expired with no refresh token either), goes
  /// straight to `unauthenticated`; otherwise fetches the current profile
  /// (which also exercises [DioClient]'s refresh-on-401 path if the access
  /// token turns out to be stale) to confirm the session is actually valid.
  /// Also fires off FCM token registration on success, without blocking on it.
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

  /// Logs in, persists the returned tokens, and hydrates [AuthState.user].
  /// Rethrows on failure (after recording a user-facing [AuthState.error])
  /// so the login screen's own try/catch can show a loading-state reset.
  Future<void> login(String email, String password) async {
    try {
      final result = await _authApi.login(email, password);
      await StorageService.instance.saveTokens(
        accessToken: result.accessToken,
        refreshToken: result.refreshToken,
      );
      // A previous account's cached responses must never leak into this
      // session if the device switched users without a full app restart.
      DioClient.instance.clearCache();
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

  /// Maps a raw login exception to a short human-readable message, since
  /// the underlying error is usually a Dio/network exception whose
  /// `toString()` isn't fit to show a user.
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

  /// Unregisters push, tells the backend to invalidate the session, clears
  /// local tokens, and resets state to `unauthenticated` — in that order,
  /// so the unregister/logout calls still go out with a valid token before
  /// it's wiped.
  Future<void> logout() async {
    await PushNotificationService.instance.unregisterToken();
    await _authApi.logout();
    await StorageService.instance.clearTokens();
    DioClient.instance.clearCache();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  /// Toggles the local-only "technician mode" UI switch (see
  /// [StorageService.isTechnicianMode] — not a server-side role).
  Future<void> setTechnicianMode(bool value) async {
    await StorageService.instance.setTechnicianMode(value);
    state = state.copyWith(technicianMode: value);
  }

  /// Updates the cached [User] in place (e.g. after editing the profile or
  /// uploading a new avatar) so every screen watching [authProvider] reflects
  /// it immediately, without a full re-login or profile re-fetch.
  void updateUser(User user) {
    state = state.copyWith(user: user);
  }
}

/// App-wide auth/session state, consumed by the router for redirect
/// decisions and by screens that need the current user/role.
final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier();
});
