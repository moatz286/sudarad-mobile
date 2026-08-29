import 'package:dio/dio.dart';
import '../models/notification.dart';
import 'dio_client.dart';

/// Client for the `/notifications/*` endpoints — in-app notification feed
/// and FCM device-token registration.
class NotificationsApi {
  final Dio _dio = DioClient.instance.dio;

  /// Fetches the current user's notifications, optionally filtered to
  /// unread ones only.
  Future<List<AppNotification>> list({bool unreadOnly = false}) async {
    final response = await _dio.get('/notifications', queryParameters: {
      if (unreadOnly) 'unreadOnly': 'true',
    });
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Number of unread notifications, used for a badge count. Tolerates the
  /// backend returning either a bare number or `{count: n}`.
  Future<int> unreadCount() async {
    final response = await _dio.get('/notifications/unread-count');
    final data = response.data['data'] ?? response.data;
    if (data is Map) return (data['count'] as num?)?.toInt() ?? 0;
    return (data as num?)?.toInt() ?? 0;
  }

  /// Marks one notification as read.
  Future<void> markRead(String id) async {
    await _dio.patch('/notifications/$id/read');
  }

  /// Marks every notification for the current user as read.
  Future<void> markAllRead() async {
    await _dio.patch('/notifications/read-all');
  }

  /// Removes a notification from the feed.
  Future<void> delete(String id) async {
    await _dio.delete('/notifications/$id');
  }

  /// Registers this device's current FCM token with the backend so it can
  /// receive remote push. Called on login and on token refresh.
  Future<void> registerFcmToken(String token) async {
    await _dio.post('/notifications/fcm-token', data: {'token': token});
  }

  /// Removes this device's FCM token registration, called on logout.
  Future<void> unregisterFcmToken() async {
    await _dio.delete('/notifications/fcm-token');
  }

  /// Submits an in-app "report an issue" form, separate from the full
  /// support-ticket flow ([SupportApi]) — used for lightweight one-off
  /// feedback rather than a tracked ticket.
  Future<void> reportIssue({
    required String category,
    required String title,
    required String description,
  }) async {
    await _dio.post('/notifications/report-issue', data: {
      'category': category,
      'title': title,
      'description': description,
    });
  }
}
