/// Notification types raised by peer consultations (radiologist-to-radiologist).
const consultationNotificationTypes = {
  'CONSULTATION_REQUEST',
  'CONSULTATION_RESPONSE',
  'CONSULTATION_MESSAGE',
};

/// The in-app route that tapping a notification (or its push) should open,
/// or null when it has no destination. Built from `consultationId` rather
/// than from a server-sent path, and works with FCM `data` too (all-string
/// values) since it only reads strings.
String? notificationRoute({required String? type, required Map<String, dynamic>? data}) {
  if (type == null || !consultationNotificationTypes.contains(type)) return null;
  final id = data?['consultationId'];
  if (id is! String || id.isEmpty) return null;
  return '/radiologist/collaboration/${Uri.encodeComponent(id)}';
}

/// An in-app notification (study assigned, report ready, deadline warning,
/// etc.) shown in the notifications feed.
class AppNotification {
  final String id;
  final String userId;
  final String type;
  final String title;
  final String message;
  final Map<String, dynamic>? data;
  final bool isRead;
  final DateTime? readAt;
  final DateTime createdAt;

  const AppNotification({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.message,
    this.data,
    required this.isRead,
    this.readAt,
    required this.createdAt,
  });

  /// Where tapping this notification should go, if anywhere.
  String? get routePath => notificationRoute(type: type, data: data);

  /// The consultation this notification is about (CONSULTATION_* types only).
  String? get consultationId {
    if (!consultationNotificationTypes.contains(type)) return null;
    final id = data?['consultationId'];
    return id is String && id.isNotEmpty ? id : null;
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      userId: json['userId'] as String,
      type: json['type'] as String? ?? 'GENERAL',
      title: json['title'] as String? ?? '',
      message: json['message'] as String? ?? '',
      data: json['data'] as Map<String, dynamic>?,
      isRead: json['isRead'] as bool? ?? false,
      readAt: json['readAt'] != null
          ? DateTime.tryParse(json['readAt'] as String)
          : null,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
