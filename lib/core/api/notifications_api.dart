import 'package:dio/dio.dart';
import '../models/notification.dart';
import 'dio_client.dart';

class NotificationsApi {
  final Dio _dio = DioClient.instance.dio;

  Future<List<AppNotification>> list({bool unreadOnly = false}) async {
    final response = await _dio.get('/notifications', queryParameters: {
      if (unreadOnly) 'unreadOnly': 'true',
    });
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int> unreadCount() async {
    final response = await _dio.get('/notifications/unread-count');
    final data = response.data['data'] ?? response.data;
    if (data is Map) return (data['count'] as num?)?.toInt() ?? 0;
    return (data as num?)?.toInt() ?? 0;
  }

  Future<void> markRead(String id) async {
    await _dio.patch('/notifications/$id/read');
  }

  Future<void> markAllRead() async {
    await _dio.patch('/notifications/read-all');
  }

  Future<void> delete(String id) async {
    await _dio.delete('/notifications/$id');
  }

  Future<void> registerFcmToken(String token) async {
    await _dio.post('/notifications/fcm-token', data: {'token': token});
  }

  Future<void> unregisterFcmToken() async {
    await _dio.delete('/notifications/fcm-token');
  }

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
