import '../../l10n/generated/app_localizations.dart';
import 'ticket_message.dart';

/// What area of the product a support ticket concerns.
enum TicketCategory {
  upload, scannerAgent, dicomViewer, account, report, billing, onboarding, training, technical, other;

  static TicketCategory fromJson(String value) {
    switch (value) {
      case 'UPLOAD': return TicketCategory.upload;
      case 'SCANNER_AGENT': return TicketCategory.scannerAgent;
      case 'DICOM_VIEWER': return TicketCategory.dicomViewer;
      case 'ACCOUNT': return TicketCategory.account;
      case 'REPORT': return TicketCategory.report;
      case 'BILLING': return TicketCategory.billing;
      case 'ONBOARDING': return TicketCategory.onboarding;
      case 'TRAINING': return TicketCategory.training;
      case 'TECHNICAL': return TicketCategory.technical;
      default: return TicketCategory.other;
    }
  }

  String toJson() {
    switch (this) {
      case TicketCategory.upload: return 'UPLOAD';
      case TicketCategory.scannerAgent: return 'SCANNER_AGENT';
      case TicketCategory.dicomViewer: return 'DICOM_VIEWER';
      case TicketCategory.account: return 'ACCOUNT';
      case TicketCategory.report: return 'REPORT';
      case TicketCategory.billing: return 'BILLING';
      case TicketCategory.onboarding: return 'ONBOARDING';
      case TicketCategory.training: return 'TRAINING';
      case TicketCategory.technical: return 'TECHNICAL';
      case TicketCategory.other: return 'OTHER';
    }
  }

  String label(AppLocalizations l10n) {
    switch (this) {
      case TicketCategory.upload: return l10n.common_ticketCategory_upload;
      case TicketCategory.scannerAgent: return l10n.common_ticketCategory_scannerAgent;
      case TicketCategory.dicomViewer: return l10n.common_ticketCategory_dicomViewer;
      case TicketCategory.account: return l10n.common_ticketCategory_account;
      case TicketCategory.report: return l10n.common_ticketCategory_report;
      case TicketCategory.billing: return l10n.common_ticketCategory_billing;
      case TicketCategory.onboarding: return l10n.common_ticketCategory_onboarding;
      case TicketCategory.training: return l10n.common_ticketCategory_training;
      case TicketCategory.technical: return l10n.common_ticketCategory_technical;
      case TicketCategory.other: return l10n.common_ticketCategory_other;
    }
  }
}

/// How urgently a support ticket needs a response.
enum TicketPriority {
  low, normal, high, urgent;

  static TicketPriority fromJson(String value) {
    switch (value) {
      case 'LOW': return TicketPriority.low;
      case 'HIGH': return TicketPriority.high;
      case 'URGENT': return TicketPriority.urgent;
      default: return TicketPriority.normal;
    }
  }

  String toJson() {
    switch (this) {
      case TicketPriority.low: return 'LOW';
      case TicketPriority.normal: return 'NORMAL';
      case TicketPriority.high: return 'HIGH';
      case TicketPriority.urgent: return 'URGENT';
    }
  }

  String label(AppLocalizations l10n) {
    switch (this) {
      case TicketPriority.low: return l10n.common_ticketPriority_low;
      case TicketPriority.normal: return l10n.common_ticketPriority_normal;
      case TicketPriority.high: return l10n.common_ticketPriority_high;
      case TicketPriority.urgent: return l10n.common_ticketPriority_urgent;
    }
  }
}

/// Where a support ticket is in its lifecycle.
enum TicketStatus {
  open, inProgress, waitingForCenter, resolved, closed;

  static TicketStatus fromJson(String value) {
    switch (value) {
      case 'OPEN': return TicketStatus.open;
      case 'IN_PROGRESS': return TicketStatus.inProgress;
      case 'WAITING_FOR_CENTER': return TicketStatus.waitingForCenter;
      case 'RESOLVED': return TicketStatus.resolved;
      case 'CLOSED': return TicketStatus.closed;
      default: return TicketStatus.open;
    }
  }

  String toJson() {
    switch (this) {
      case TicketStatus.open: return 'OPEN';
      case TicketStatus.inProgress: return 'IN_PROGRESS';
      case TicketStatus.waitingForCenter: return 'WAITING_FOR_CENTER';
      case TicketStatus.resolved: return 'RESOLVED';
      case TicketStatus.closed: return 'CLOSED';
    }
  }

  String label(AppLocalizations l10n) {
    switch (this) {
      case TicketStatus.open: return l10n.common_ticketStatus_open;
      case TicketStatus.inProgress: return l10n.common_ticketStatus_inProgress;
      case TicketStatus.waitingForCenter: return l10n.common_ticketStatus_waitingForCenter;
      case TicketStatus.resolved: return l10n.common_ticketStatus_resolved;
      case TicketStatus.closed: return l10n.common_ticketStatus_closed;
    }
  }
}

/// Whether a ticket is meeting its SLA response/resolution deadlines.
enum SlaStatus {
  overdue, atRisk, onTrack;

  static SlaStatus fromJson(String? value) {
    switch (value) {
      case 'OVERDUE': return SlaStatus.overdue;
      case 'AT_RISK': return SlaStatus.atRisk;
      default: return SlaStatus.onTrack;
    }
  }
}

/// A help-center support ticket, with its SLA state and message thread.
class SupportTicket {
  final String id;
  final String ticketNumber;
  final String? centerId;
  final String? centerName;
  final String userId;
  final TicketCategory category;
  final TicketPriority priority;
  final TicketStatus status;
  final String title;
  final String description;
  final List<String> attachments;
  final SlaStatus slaStatus;
  final DateTime? responseDeadline;
  final DateTime? resolutionDeadline;
  final bool slaBreached;
  final List<TicketMessage> messages;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SupportTicket({
    required this.id,
    required this.ticketNumber,
    this.centerId,
    this.centerName,
    required this.userId,
    required this.category,
    this.priority = TicketPriority.normal,
    this.status = TicketStatus.open,
    required this.title,
    required this.description,
    this.attachments = const [],
    this.slaStatus = SlaStatus.onTrack,
    this.responseDeadline,
    this.resolutionDeadline,
    this.slaBreached = false,
    this.messages = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  /// Whether the ticket has breached its SLA response/resolution deadline.
  bool get isOverdue => slaStatus == SlaStatus.overdue;

  /// Short relative-time label (e.g. "5m ago", "2h ago") for list display.
  String get timeAgo {
    final diff = DateTime.now().difference(createdAt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  factory SupportTicket.fromJson(Map<String, dynamic> json) {
    return SupportTicket(
      id: json['id'] as String,
      ticketNumber: json['ticketNumber'] as String? ?? '',
      centerId: json['centerId'] as String?,
      centerName: (json['center'] as Map<String, dynamic>?)?['name'] as String?,
      userId: json['userId'] as String? ?? '',
      category: TicketCategory.fromJson(json['category'] as String? ?? 'OTHER'),
      priority: TicketPriority.fromJson(json['priority'] as String? ?? 'NORMAL'),
      status: TicketStatus.fromJson(json['status'] as String? ?? 'OPEN'),
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      attachments: (json['attachments'] as List?)?.map((e) => e as String).toList() ?? const [],
      slaStatus: SlaStatus.fromJson(json['slaStatus'] as String?),
      responseDeadline: json['responseDeadline'] != null ? DateTime.tryParse(json['responseDeadline'] as String) : null,
      resolutionDeadline: json['resolutionDeadline'] != null ? DateTime.tryParse(json['resolutionDeadline'] as String) : null,
      slaBreached: json['slaBreached'] as bool? ?? false,
      messages: (json['messages'] as List?)
              ?.map((e) {
                try {
                  return TicketMessage.fromJson(e as Map<String, dynamic>);
                } catch (_) {
                  return null;
                }
              })
              .whereType<TicketMessage>()
              .toList() ??
          const [],
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
