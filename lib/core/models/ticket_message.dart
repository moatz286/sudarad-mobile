class TicketMessage {
  final String id;
  final String ticketId;
  final String senderId;
  final String senderRole;
  final String message;
  final List<String> attachments;
  final bool isInternal;
  final DateTime? readAt;
  final DateTime createdAt;

  const TicketMessage({
    required this.id,
    required this.ticketId,
    required this.senderId,
    required this.senderRole,
    required this.message,
    this.attachments = const [],
    this.isInternal = false,
    this.readAt,
    required this.createdAt,
  });

  /// True when this message came from the center/mobile side rather than
  /// SYSTEM_ADMIN support staff.
  bool get isFromCenter => senderRole != 'SYSTEM_ADMIN';

  factory TicketMessage.fromJson(Map<String, dynamic> json) {
    return TicketMessage(
      id: json['id'] as String,
      ticketId: json['ticketId'] as String? ?? '',
      senderId: json['senderId'] as String? ?? '',
      senderRole: json['senderRole'] as String? ?? '',
      message: json['message'] as String? ?? '',
      attachments: (json['attachments'] as List?)?.map((e) => e as String).toList() ?? const [],
      isInternal: json['isInternal'] as bool? ?? false,
      readAt: json['readAt'] != null ? DateTime.tryParse(json['readAt'] as String) : null,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'ticketId': ticketId,
        'senderId': senderId,
        'senderRole': senderRole,
        'message': message,
        'attachments': attachments,
        'isInternal': isInternal,
        'readAt': readAt?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
      };
}
