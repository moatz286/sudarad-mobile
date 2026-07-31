import 'package:dio/dio.dart';

const String kOfflineErrorMessage =
    'No internet connection. Check your network and try again.';

/// True if [error] is a connectivity failure (no network, DNS failure,
/// timed-out connection) rather than a server-side or validation error.
bool isOfflineError(Object error) {
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return true;
      default:
        return false;
    }
  }
  return false;
}

/// Picks the right message for a failed request: a clear "you're offline"
/// message when [error] is a connectivity failure, otherwise [fallback] -
/// the screen's existing, more specific copy (e.g. "Failed to load
/// bookmarks"). Keeps every call site's wording for real errors unchanged;
/// only the offline case is special-cased so users aren't shown a
/// misleading "failed to load" when the real problem is their connection.
String friendlyErrorMessage(Object error, {required String fallback}) =>
    isOfflineError(error) ? kOfflineErrorMessage : fallback;
