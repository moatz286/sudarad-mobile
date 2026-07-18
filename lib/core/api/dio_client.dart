import 'dart:async';
import 'package:dio/dio.dart';
import '../services/storage_service.dart';

/// Base URL is injectable via `--dart-define=API_BASE_URL=https://...` so
/// development/staging builds never accidentally hit production without
/// being told to. Defaults to the same Cloud Run staging host the web
/// frontend uses (src/api/axios.ts) — staging-api.sudarad.io is not a real
/// DNS record.
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://sudarad-api-staging-157257014255.me-central1.run.app',
);

/// Wraps a single Dio instance with a JWT-refresh interceptor. On a 401, the
/// original request is paused, a single in-flight `/auth/refresh` call is
/// made (concurrent 401s all await the same refresh future), and the
/// request is retried once with the new access token. If refresh fails,
/// tokens are cleared and [onAuthFailure] is invoked so the app can route
/// to the login screen.
class DioClient {
  DioClient._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: '$apiBaseUrl/api/v1',
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await StorageService.instance.getAccessToken();
          if (token != null && !options.extra.containsKey('skipAuth')) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          // Cloud Run's frontend occasionally resets a just-opened connection
          // in a way dart:io's HttpClient surfaces as "Connection closed
          // before full header was received" (no error.response at all) —
          // Chrome's network stack silently retries around this, dart:io
          // doesn't. Mirrors the same one-shot retry the web frontend already
          // does for this in src/api/axios.ts.
          final isConnectionError = error.type == DioExceptionType.connectionError;
          final alreadyRetried = error.requestOptions.extra['retriedConnectionError'] == true;
          if (isConnectionError && !alreadyRetried) {
            try {
              await Future<void>.delayed(const Duration(milliseconds: 500));
              final retryOptions = error.requestOptions;
              retryOptions.extra['retriedConnectionError'] = true;
              final response = await _dio.fetch(retryOptions);
              handler.resolve(response);
              return;
            } catch (_) {
              // Fall through to normal error handling below.
            }
          }

          final isAuthRoute = error.requestOptions.path.contains('/auth/');
          if (error.response?.statusCode == 401 && !isAuthRoute) {
            try {
              final newToken = await _refreshToken();
              final retryOptions = error.requestOptions;
              retryOptions.headers['Authorization'] = 'Bearer $newToken';
              final response = await _dio.fetch(retryOptions);
              handler.resolve(response);
              return;
            } catch (_) {
              await StorageService.instance.clearTokens();
              onAuthFailure?.call();
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  static final DioClient instance = DioClient._internal();

  late final Dio _dio;
  Dio get dio => _dio;

  /// Set by the auth provider at startup; called when refresh fails so the
  /// router can redirect to /login.
  void Function()? onAuthFailure;

  Completer<String>? _refreshCompleter;

  Future<String> _refreshToken() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    final completer = Completer<String>();
    _refreshCompleter = completer;

    try {
      final refreshToken = await StorageService.instance.getRefreshToken();
      if (refreshToken == null) {
        throw DioException(
          requestOptions: RequestOptions(path: '/auth/refresh'),
          error: 'No refresh token stored',
        );
      }

      final response = await Dio(BaseOptions(baseUrl: '$apiBaseUrl/api/v1'))
          .post('/auth/refresh', data: {'refreshToken': refreshToken});

      final data = response.data['data'] as Map<String, dynamic>;
      final newAccessToken = data['accessToken'] as String;
      final newRefreshToken = data['refreshToken'] as String;

      await StorageService.instance.saveTokens(
        accessToken: newAccessToken,
        refreshToken: newRefreshToken,
      );

      completer.complete(newAccessToken);
      return newAccessToken;
    } catch (e) {
      completer.completeError(e);
      rethrow;
    } finally {
      _refreshCompleter = null;
    }
  }
}
