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

/// Extracts a real, user-readable reason from [error] instead of a raw
/// exception dump (e.g. `DioException [bad response]: This exception was
/// thrown because the response has a status code of 403 and...`) — the kind
/// of message that was showing up verbatim in the upload tray. Prefers the
/// backend's own `message` (HttpExceptionFilter always sends one, e.g.
/// "Study belongs to a different center" — specific and actually actionable
/// for the person seeing it), falls back to [kOfflineErrorMessage] for a
/// connectivity failure, then to [fallback] for anything else.
String extractApiErrorMessage(Object error, {String fallback = 'Something went wrong. Please try again.'}) {
  if (isOfflineError(error)) return kOfflineErrorMessage;

  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      final message = data['message'];
      if (message is String && message.isNotEmpty) return message;
      if (message is List && message.isNotEmpty) return message.join('; ');
    }
    final status = error.response?.statusCode;
    if (status != null) return 'Request failed (error $status). Please try again.';
  }

  return fallback;
}
