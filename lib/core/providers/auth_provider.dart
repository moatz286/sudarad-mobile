import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import '../api/auth_api.dart';
import '../models/user.dart';
import '../services/biometric_auth_service.dart';
import '../services/push_notification_service.dart';
import '../services/storage_service.dart';
import '../api/dio_client.dart';
import 'upload_provider.dart';
import '../../features/center/dashboard/center_dashboard_screen.dart';
import '../../features/radiologist/dashboard/radiologist_dashboard_screen.dart';
import '../../features/registrar/dashboard/registrar_dashboard_screen.dart';
import '../../features/technician/dashboard/technician_dashboard_screen.dart';

/// Coarse auth lifecycle state; `unknown` is the initial value before
/// [AuthNotifier.bootstrap] resolves, and drives the splash screen's
/// routing decision. `locked`: a valid session exists but biometric app-lock
/// is enabled and hasn't been passed yet this launch/resume — distinct from
/// `unauthenticated` (no session at all, needs email+password) and
/// `authenticated` (usable now).
enum AuthStatus { unknown, authenticated, unauthenticated, locked }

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
  AuthNotifier(this._ref) : super(const AuthState()) {
    DioClient.instance.onAuthFailure = () {
      state = const AuthState(status: AuthStatus.unauthenticated);
    };
  }

  final Ref _ref;
  final _authApi = AuthApi();

  /// Fires the same fetch the user's landing dashboard makes on its own
  /// (mirrors [_homeForRole] in app_router.dart), before the router has
  /// even navigated there — splash is still showing (on cold start) or the
  /// login screen hasn't finished popping (on login). [DioClient]'s GET
  /// cache means the dashboard's own fetch, moments later, resolves
  /// instantly from this instead of hitting the network again. Riverpod's
  /// `autoDispose` may tear the provider itself back down before the
  /// dashboard attaches as a listener, but that's fine — the underlying
  /// response is already cached at the Dio layer either way. Best-effort:
  /// a failure here is silently dropped since the dashboard will just fetch
  /// for real when it mounts, exactly as it does today.
  void _prefetchHome(UserRole role, bool technicianMode) {
    switch (role) {
      case UserRole.radiologist:
        unawaited(_prefetch(() => _ref.read(radiologistDashboardProvider.future)));
      case UserRole.registrar:
        unawaited(_prefetch(() => _ref.read(registrarCasesProvider.future)));
      case UserRole.medicalCenterAdmin:
        if (technicianMode) {
          unawaited(_prefetch(() => _ref.read(pendingRequestsProvider.future)));
        } else {
          unawaited(_prefetch(() => _ref.read(centerDashboardProvider.future)));
        }
      case UserRole.systemAdmin:
      case UserRole.accountant:
      case UserRole.supportAgent:
        break;
    }
  }

  Future<void> _prefetch(Future<void> Function() read) async {
    try {
      await read();
    } catch (_) {
      // Best-effort only — the destination dashboard fetches for real (and
      // surfaces its own error UI) when it mounts regardless.
    }
  }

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
      final user = User.fromJson(profile);
      final technicianMode = StorageService.instance.isTechnicianMode;
      if (await _biometricLockActive()) {
        state = AuthState(status: AuthStatus.locked, user: user, technicianMode: technicianMode);
        return;
      }
      state = AuthState(
        status: AuthStatus.authenticated,
        user: user,
        technicianMode: technicianMode,
      );
      _prefetchHome(user.role, technicianMode);
      unawaited(PushNotificationService.instance.registerToken());
    } catch (_) {
      await StorageService.instance.clearTokens();
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  /// True only if the user turned the setting on AND the device can still
  /// actually do biometric/device-credential auth — a phone that lost its
  /// enrollment after the setting was turned on must not lock its owner out.
  Future<bool> _biometricLockActive() async {
    if (!StorageService.instance.biometricLoginEnabled) return false;
    return BiometricAuthService.instance.isSupported();
  }

  // Showing Android's native biometric dialog itself pauses/resumes the
  // Flutter Activity as a side effect of the system dialog taking and then
  // releasing focus — indistinguishable, from didChangeAppLifecycleState's
  // point of view, from the user actually backgrounding the whole app. Left
  // unguarded, a *successful* unlock's own dialog-close event re-triggers
  // lockIfNeeded() and locks the app right back, looping the prompt. The
  // resume event isn't synchronous with authenticate() returning — it can
  // arrive a variable, device-dependent beat later — so this is a cooldown
  // window since the last biometric interaction, not a simple in-flight
  // flag: a flag cleared the moment unlock() returns already proved too
  // narrow on-device (one observed extra spurious re-lock before the
  // resume noise settled).
  DateTime? _lastBiometricInteractionAt;
  static const _biometricResumeCooldown = Duration(seconds: 3);

  bool get _withinBiometricResumeCooldown {
    final last = _lastBiometricInteractionAt;
    return last != null && DateTime.now().difference(last) < _biometricResumeCooldown;
  }

  /// Re-locks an already-authenticated session — called when the app resumes
  /// from the background, mirroring the same gate bootstrap() applies on
  /// cold start.
  Future<void> lockIfNeeded() async {
    if (_withinBiometricResumeCooldown) return;
    if (state.status != AuthStatus.authenticated) return;
    if (await _biometricLockActive()) {
      state = state.copyWith(status: AuthStatus.locked);
    }
  }

  /// Runs the biometric/device-credential prompt; on success moves from
  /// `locked` back to `authenticated`. Returns whether it succeeded so the
  /// lock screen can show a retry affordance rather than silently doing
  /// nothing.
  Future<bool> unlock({String? reason}) async {
    final ok = await verifyBiometric(reason: reason);
    if (ok) {
      state = state.copyWith(status: AuthStatus.authenticated);
      final user = state.user;
      if (user != null) _prefetchHome(user.role, state.technicianMode);
      unawaited(PushNotificationService.instance.registerToken());
    }
    return ok;
  }

  /// The one place that ever calls BiometricAuthService.authenticate() —
  /// every caller (unlock() above, and Profile's "confirm before enabling
  /// the toggle" check) must go through here, not the service directly.
  /// Profile calling the service on its own was the exact same lifecycle
  /// race as unlock() had, just with a nastier failure mode: the toggle's
  /// own confirmation prompt would authenticate successfully, persist the
  /// setting, and then a delayed resume event from that same prompt closing
  /// would immediately see the now-enabled setting and lock the
  /// just-authenticated session right back — surfacing as the lock screen's
  /// own prompt firing a second time, unprompted, right after the toggle.
  Future<bool> verifyBiometric({String? reason}) async {
    // Set before *and* after — the dialog's own open+close cycle is what
    // generates the pause/resume noise, spanning the whole call, not just
    // the instant authenticate() resolves.
    _lastBiometricInteractionAt = DateTime.now();
    try {
      return reason == null
          ? await BiometricAuthService.instance.authenticate()
          : await BiometricAuthService.instance.authenticate(reason: reason);
    } finally {
      _lastBiometricInteractionAt = DateTime.now();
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
      // A previous account's cached responses/upload queue must never leak
      // into this session if the device switched users without a full app
      // restart.
      DioClient.instance.clearCache();
      _ref.read(uploadQueueProvider.notifier).clear();
      final user = User.fromJson(result.user);
      final technicianMode = StorageService.instance.isTechnicianMode;
      state = AuthState(
        status: AuthStatus.authenticated,
        user: user,
        technicianMode: technicianMode,
      );
      _prefetchHome(user.role, technicianMode);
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

  /// Fingerprint sign-in from the login form: prompts for biometrics, then
  /// logs in with the credentials saved by
  /// [StorageService.saveBiometricCredentials]. Returns false if the prompt
  /// was cancelled/failed (nothing else happens); throws like [login] if the
  /// login itself fails. A 401 means the saved password is stale (changed
  /// on the web, or reset), so the saved credentials are dropped — the user
  /// has to sign in with the new password, which can re-save them.
  Future<bool> loginWithBiometric({String? reason}) async {
    final creds = await StorageService.instance.getBiometricCredentials();
    if (creds == null) return false;
    if (!await verifyBiometric(reason: reason)) return false;
    try {
      await login(creds.email, creds.password);
      return true;
    } catch (e) {
      if (e is DioException && e.response?.statusCode == 401) {
        await StorageService.instance.clearBiometricCredentials();
      }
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

  /// Registers a new user, saves tokens, and hydrates [AuthState.user].
  Future<void> signUp({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
    required UserRole role,
    String? phone,
  }) async {
    try {
      final result = await _authApi.signUp(
        firstName: firstName,
        lastName: lastName,
        email: email,
        password: password,
        role: role.toJson(),
        phone: phone,
      );
      await StorageService.instance.saveTokens(
        accessToken: result.accessToken,
        refreshToken: result.refreshToken,
      );
      DioClient.instance.clearCache();
      _ref.read(uploadQueueProvider.notifier).clear();
      final user = User.fromJson(result.user);
      final technicianMode = StorageService.instance.isTechnicianMode;
      state = AuthState(
        status: AuthStatus.authenticated,
        user: user,
        technicianMode: technicianMode,
      );
      _prefetchHome(user.role, technicianMode);
      unawaited(PushNotificationService.instance.registerToken());
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        error: _extractSignUpError(e),
      );
      rethrow;
    }
  }

  String _extractSignUpError(Object e) {
    final message = e.toString();
    if (message.contains('409') ||
        message.contains('already exists') ||
        message.contains('Conflict')) {
      return 'An account with this email already exists.';
    }
    if (message.contains('SocketException') ||
        message.contains('connection')) {
      return 'Cannot reach the server. Check your connection.';
    }
    return 'Sign up failed. Please try again.';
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
    _ref.read(uploadQueueProvider.notifier).clear();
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
  return AuthNotifier(ref);
});
