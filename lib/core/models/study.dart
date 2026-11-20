import '../../l10n/generated/app_localizations.dart';
import 'study_request.dart';

/// Real backend status enum (`StudyStatus`). Urgency is conveyed separately
/// via the `isUrgent` boolean, not the (largely vestigial) URGENT status value.
enum StudyStatus {
  pending,
  claimed,
  inProgress,
  completed,
  rebound,
  urgent,
  cancelled;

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
      case 'CANCELLED':
        return StudyStatus.cancelled;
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
      case StudyStatus.cancelled:
        return 'CANCELLED';
      case StudyStatus.urgent:
        return 'URGENT';
    }
  }

  String label(AppLocalizations l10n) {
    switch (this) {
      case StudyStatus.pending:
        return l10n.common_studyStatus_pending;
      case StudyStatus.claimed:
        return l10n.common_studyStatus_claimed;
      case StudyStatus.inProgress:
        return l10n.common_studyStatus_inProgress;
      case StudyStatus.completed:
        return l10n.common_studyStatus_completed;
      case StudyStatus.rebound:
        return l10n.common_studyStatus_rebound;
      case StudyStatus.urgent:
        return l10n.common_studyStatus_urgent;
      case StudyStatus.cancelled:
        return l10n.common_studyStatus_cancelled;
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
  final PatientIdType patientIdType;
  final String? guardianRelationship;
  final Modality? modality;
  final String modalityRaw;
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

  /// Room-shift escalation: `OWNER` (reserved for the radiologist on shift),
  /// `ROOM` (open to the room's members only), or null (ordinary pool).
  final String? shiftStage;

  /// End of the current shift window — the next escalation step happens then.
  final DateTime? shiftDeadlineAt;

  const Study({
    required this.id,
    required this.studyInstanceUID,
    required this.patientId,
    required this.patientName,
    this.patientAge,
    this.patientGender,
    this.patientIdType = PatientIdType.nationalId,
    this.guardianRelationship,
    required this.modality,
    required this.modalityRaw,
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
    this.shiftStage,
    this.shiftDeadlineAt,
  });

  Study copyWith({
    String? patientId,
    String? patientName,
    int? patientAge,
    String? patientGender,
    PatientIdType? patientIdType,
    String? guardianRelationship,
    Modality? modality,
    String? description,
    bool? isTumorCase,
  }) {
    return Study(
      id: id,
      studyInstanceUID: studyInstanceUID,
      patientId: patientId ?? this.patientId,
      patientName: patientName ?? this.patientName,
      patientAge: patientAge ?? this.patientAge,
      patientGender: patientGender ?? this.patientGender,
      patientIdType: patientIdType ?? this.patientIdType,
      guardianRelationship: guardianRelationship ?? this.guardianRelationship,
      modality: modality ?? this.modality,
      modalityRaw: modality?.toJson() ?? modalityRaw,
      modalitySubtype: modalitySubtype,
      description: description ?? this.description,
      isTumorCase: isTumorCase ?? this.isTumorCase,
      isUrgent: isUrgent,
      status: status,
      price: price,
      priceDiscount: priceDiscount,
      centerId: centerId,
      deadline: deadline,
      completedAt: completedAt,
      createdAt: createdAt,
      shiftStage: shiftStage,
      shiftDeadlineAt: shiftDeadlineAt,
    );
  }

  bool get isOverdue =>
      deadline != null &&
      DateTime.now().isAfter(deadline!) &&
      status != StudyStatus.completed;

  /// Human-readable modality text - the enum's label when recognized, else
  /// the raw backend string as-is (e.g. a DICOM tag like "OT" the app has
  /// no dedicated slot for).
  String modalityLabel(AppLocalizations l10n) => modality?.label(l10n) ?? modalityRaw;

  /// Modality code for [ModalityBadge] - same idea as [modalityLabel] but
  /// matching the enum's short `toJson()` codes ("CT", "MRI", ...) for
  /// known values, so badge coloring still works via `AppColors.modalityColor`.
  String get modalityCode => modality?.toJson() ?? modalityRaw;

  factory Study.fromJson(Map<String, dynamic> json) {
    return Study(
      id: json['id'] as String,
      studyInstanceUID: json['studyInstanceUID'] as String,
      patientId: json['patientId'] as String? ?? '',
      patientName: json['patientName'] as String? ?? '',
      patientAge: json['patientAge'] as int?,
      patientGender: json['patientGender'] as String?,
      patientIdType: PatientIdType.fromJson(json['patientIdType'] as String? ?? 'NATIONAL_ID'),
      guardianRelationship: json['guardianRelationship'] as String?,
      modality: Modality.tryParse(json['modality'] as String? ?? ''),
      modalityRaw: json['modality'] as String? ?? '',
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
      shiftStage: json['shiftStage'] as String?,
      shiftDeadlineAt: json['shiftDeadlineAt'] != null
          ? DateTime.tryParse(json['shiftDeadlineAt'] as String)
          : null,
    );
  }
}
