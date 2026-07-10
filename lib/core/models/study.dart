import 'study_request.dart';

/// Real backend status enum (`StudyStatus`). Urgency is conveyed separately
/// via the `isUrgent` boolean, not the (largely vestigial) URGENT status value.
enum StudyStatus {
  pending,
  claimed,
  inProgress,
  completed,
  rebound,
  urgent;

  static StudyStatus fromJson(String value) {
    switch (value) {
      case 'PENDING':
        return StudyStatus.pending;
      case 'CLAIMED':
        return StudyStatus.claimed;
      case 'IN_PROGRESS':
        return StudyStatus.inProgress;
      case 'COMPLETED':
        return StudyStatus.completed;
      case 'REBOUND':
        return StudyStatus.rebound;
      case 'URGENT':
        return StudyStatus.urgent;
      default:
        throw ArgumentError('Unknown StudyStatus: $value');
    }
  }

  String toJson() {
    switch (this) {
      case StudyStatus.pending:
        return 'PENDING';
      case StudyStatus.claimed:
        return 'CLAIMED';
      case StudyStatus.inProgress:
        return 'IN_PROGRESS';
      case StudyStatus.completed:
        return 'COMPLETED';
      case StudyStatus.rebound:
        return 'REBOUND';
      case StudyStatus.urgent:
        return 'URGENT';
    }
  }

  String get label {
    switch (this) {
      case StudyStatus.pending:
        return 'Pending';
      case StudyStatus.claimed:
        return 'Claimed';
      case StudyStatus.inProgress:
        return 'In Progress';
      case StudyStatus.completed:
        return 'Completed';
      case StudyStatus.rebound:
        return 'Rebound';
      case StudyStatus.urgent:
        return 'Urgent';
    }
  }
}

class Study {
  final String id;
  final String studyInstanceUID;
  final String patientId;
  final String patientName;
  final int? patientAge;
  final String? patientGender;
  final Modality modality;
  final String? modalitySubtype;
  final String? description;
  final bool isTumorCase;
  final bool isUrgent;
  final StudyStatus status;
  final num price;
  final num priceDiscount;
  final String centerId;
  final DateTime? deadline;
  final DateTime? completedAt;
  final DateTime createdAt;

  const Study({
    required this.id,
    required this.studyInstanceUID,
    required this.patientId,
    required this.patientName,
    this.patientAge,
    this.patientGender,
    required this.modality,
    this.modalitySubtype,
    this.description,
    this.isTumorCase = false,
    this.isUrgent = false,
    required this.status,
    this.price = 0,
    this.priceDiscount = 0,
    required this.centerId,
    this.deadline,
    this.completedAt,
    required this.createdAt,
  });

  bool get isOverdue =>
      deadline != null && DateTime.now().isAfter(deadline!) && status != StudyStatus.completed;

  factory Study.fromJson(Map<String, dynamic> json) {
    return Study(
      id: json['id'] as String,
      studyInstanceUID: json['studyInstanceUID'] as String,
      patientId: json['patientId'] as String? ?? '',
      patientName: json['patientName'] as String? ?? '',
      patientAge: json['patientAge'] as int?,
      patientGender: json['patientGender'] as String?,
      modality: Modality.fromJson(json['modality'] as String),
      modalitySubtype: json['modalitySubtype'] as String?,
      description: json['description'] as String?,
      isTumorCase: json['isTumorCase'] as bool? ?? false,
      isUrgent: json['isUrgent'] as bool? ?? false,
      status: StudyStatus.fromJson(json['status'] as String),
      price: json['price'] as num? ?? 0,
      priceDiscount: json['priceDiscount'] as num? ?? 0,
      centerId: json['centerId'] as String? ?? '',
      deadline: json['deadline'] != null
          ? DateTime.tryParse(json['deadline'] as String)
          : null,
      completedAt: json['completedAt'] != null
          ? DateTime.tryParse(json['completedAt'] as String)
          : null,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
