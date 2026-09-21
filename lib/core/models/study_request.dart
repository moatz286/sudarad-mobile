import '../../l10n/generated/app_localizations.dart';

/// Real backend modality enum (`Study`/`StudyRequest`.modality). There is no
/// US/NM support server-side — only these four values are valid.
enum Modality {
  ct,
  mri,
  xray,
  fluoroscopy;

  static Modality fromJson(String value) {
    switch (value) {
      case 'CT':
        return Modality.ct;
      case 'MRI':
        return Modality.mri;
      case 'XRAY':
        return Modality.xray;
      case 'FLUOROSCOPY':
        return Modality.fluoroscopy;
      default:
        throw ArgumentError('Unknown modality: $value');
    }
  }

  /// Same mapping as [fromJson], but returns null instead of throwing for
  /// values the backend's enum doesn't cover. Real DICOM sources (e.g. the
  /// scanner-agent bridge) can produce a `Study.modality` outside the 4
  /// backend-known values - callers that display already-created studies
  /// should use this instead of [fromJson] so an unrecognized value doesn't
  /// crash the whole list.
  static Modality? tryParse(String value) {
    try {
      return fromJson(value);
    } on ArgumentError {
      return null;
    }
  }

  String toJson() {
    switch (this) {
      case Modality.ct:
        return 'CT';
      case Modality.mri:
        return 'MRI';
      case Modality.xray:
        return 'XRAY';
      case Modality.fluoroscopy:
        return 'FLUOROSCOPY';
    }
  }

  String label(AppLocalizations l10n) {
    switch (this) {
      case Modality.ct:
        return 'CT';
      case Modality.mri:
        return 'MRI';
      case Modality.xray:
        return l10n.common_modality_xray;
      case Modality.fluoroscopy:
        return l10n.common_modality_fluoroscopy;
    }
  }

  /// Maps a raw DICOM tag (0008,0060) Modality value to the backend's
  /// supported enum. Returns null for modalities the backend has no slot
  /// for (e.g. US, NM) — callers must prompt for manual selection.
  static Modality? fromDicomTag(String dicomModality) {
    switch (dicomModality.toUpperCase()) {
      case 'CT':
        return Modality.ct;
      case 'MR':
        return Modality.mri;
      case 'CR':
      case 'DX':
        return Modality.xray;
      case 'XA':
      case 'RF':
        return Modality.fluoroscopy;
      default:
        return null;
    }
  }
}

/// Real backend patient-identity enum (`PatientIdType`, on `Study`/
/// `StudyRequest`). Defaults to `nationalId` server-side; `guardianId`
/// requires a `guardianRelationship` free-text value alongside it.
enum PatientIdType {
  nationalId,
  passport,
  guardianId;

  static PatientIdType fromJson(String value) {
    switch (value) {
      case 'NATIONAL_ID':
        return PatientIdType.nationalId;
      case 'PASSPORT':
        return PatientIdType.passport;
      case 'GUARDIAN_ID':
        return PatientIdType.guardianId;
      default:
        throw ArgumentError('Unknown PatientIdType: $value');
    }
  }

  String toJson() {
    switch (this) {
      case PatientIdType.nationalId:
        return 'NATIONAL_ID';
      case PatientIdType.passport:
        return 'PASSPORT';
      case PatientIdType.guardianId:
        return 'GUARDIAN_ID';
    }
  }

  String label(AppLocalizations l10n) {
    switch (this) {
      case PatientIdType.nationalId:
        return l10n.common_idTypeNationalId;
      case PatientIdType.passport:
        return l10n.common_idTypePassport;
      case PatientIdType.guardianId:
        return l10n.common_idTypeGuardianId;
    }
  }
}

/// Real backend status enum (`StudyRequestStatus`): PENDING | UPLOADED | CANCELLED.
/// There is no "Scanning" or "Reported" status on StudyRequest.
enum StudyRequestStatus {
  pending,
  uploaded,
  cancelled;

  static StudyRequestStatus fromJson(String value) {
    switch (value) {
      case 'PENDING':
        return StudyRequestStatus.pending;
      case 'UPLOADED':
        return StudyRequestStatus.uploaded;
      case 'CANCELLED':
        return StudyRequestStatus.cancelled;
      default:
        throw ArgumentError('Unknown StudyRequestStatus: $value');
    }
  }

  String toJson() {
    switch (this) {
      case StudyRequestStatus.pending:
        return 'PENDING';
      case StudyRequestStatus.uploaded:
        return 'UPLOADED';
      case StudyRequestStatus.cancelled:
        return 'CANCELLED';
    }
  }

  String label(AppLocalizations l10n) {
    switch (this) {
      case StudyRequestStatus.pending:
        return l10n.common_studyRequestStatus_pending;
      case StudyRequestStatus.uploaded:
        return l10n.common_studyRequestStatus_uploaded;
      case StudyRequestStatus.cancelled:
        return l10n.common_studyRequestStatus_cancelled;
    }
  }
}

class StudyRequest {
  final String id;
  final String centerId;
  final String createdById;
  final String patientName;
  final String? patientId;
  final int? patientAge;
  final String? patientGender;
  final PatientIdType patientIdType;
  final String? guardianRelationship;
  final Modality modality;
  final String? modalitySubtype;
  final String clinicalData;
  final String clinicalQuestion;
  final String? notes;
  final num? price;
  final String? requestImageUrl;
  final String? patientDocUrl;
  final StudyRequestStatus status;
  final String? studyId;
  final DateTime createdAt;

  const StudyRequest({
    required this.id,
    required this.centerId,
    required this.createdById,
    required this.patientName,
    this.patientId,
    this.patientAge,
    this.patientGender,
    this.patientIdType = PatientIdType.nationalId,
    this.guardianRelationship,
    required this.modality,
    this.modalitySubtype,
    required this.clinicalData,
    required this.clinicalQuestion,
    this.notes,
    this.price,
    this.requestImageUrl,
    this.patientDocUrl,
    required this.status,
    this.studyId,
    required this.createdAt,
  });

  /// Client-side accession code bridge: the backend has no dedicated
  /// accessionNumber column, so on creation we prepend `ACC-XXXXXXXX` to
  /// `notes`. This extracts it back out for display/search purposes.
  String? get accessionCode {
    final n = notes;
    if (n == null) return null;
    final match = RegExp(r'^ACC-([A-Z0-9]{8})').firstMatch(n);
    return match != null ? 'ACC-${match.group(1)}' : null;
  }

  /// `notes` minus the leading accession-code token — the part a user
  /// should actually see/edit as "Notes" (re-prepend [accessionCode] before
  /// saving an edit, or the accession code is lost).
  String get freeTextNotes =>
      (notes ?? '').replaceFirst(RegExp(r'^ACC-[A-Z0-9]{8}\s?'), '');

  StudyRequest copyWith({
    String? clinicalData,
    String? clinicalQuestion,
    String? notes,
    num? price,
  }) {
    return StudyRequest(
      id: id,
      centerId: centerId,
      createdById: createdById,
      patientName: patientName,
      patientId: patientId,
      patientAge: patientAge,
      patientGender: patientGender,
      patientIdType: patientIdType,
      guardianRelationship: guardianRelationship,
      modality: modality,
      modalitySubtype: modalitySubtype,
      clinicalData: clinicalData ?? this.clinicalData,
      clinicalQuestion: clinicalQuestion ?? this.clinicalQuestion,
      notes: notes ?? this.notes,
      price: price ?? this.price,
      requestImageUrl: requestImageUrl,
      patientDocUrl: patientDocUrl,
      status: status,
      studyId: studyId,
      createdAt: createdAt,
    );
  }

  factory StudyRequest.fromJson(Map<String, dynamic> json) {
    return StudyRequest(
      id: json['id'] as String,
      centerId: json['centerId'] as String,
      createdById: json['createdById'] as String,
      patientName: json['patientName'] as String,
      patientId: json['patientId'] as String?,
      patientAge: json['patientAge'] as int?,
      patientGender: json['patientGender'] as String?,
      patientIdType: PatientIdType.fromJson(json['patientIdType'] as String? ?? 'NATIONAL_ID'),
      guardianRelationship: json['guardianRelationship'] as String?,
      modality: Modality.fromJson(json['modality'] as String),
      modalitySubtype: json['modalitySubtype'] as String?,
      clinicalData: json['clinicalData'] as String? ?? '',
      clinicalQuestion: json['clinicalQuestion'] as String? ?? '',
      notes: json['notes'] as String?,
      price: json['price'] as num?,
      requestImageUrl: json['requestImageUrl'] as String?,
      patientDocUrl: json['patientDocUrl'] as String?,
      status: StudyRequestStatus.fromJson(json['status'] as String),
      studyId: json['studyId'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
