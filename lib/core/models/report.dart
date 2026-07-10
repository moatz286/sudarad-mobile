enum ReportStatus {
  draft,
  final_,
  amended;

  static ReportStatus fromJson(String value) {
    switch (value) {
      case 'DRAFT':
        return ReportStatus.draft;
      case 'FINAL':
        return ReportStatus.final_;
      case 'AMENDED':
        return ReportStatus.amended;
      default:
        throw ArgumentError('Unknown ReportStatus: $value');
    }
  }

  String toJson() {
    switch (this) {
      case ReportStatus.draft:
        return 'DRAFT';
      case ReportStatus.final_:
        return 'FINAL';
      case ReportStatus.amended:
        return 'AMENDED';
    }
  }
}

/// Real backend Report model only has `content` + `impression` (+ unused
/// `findings` json). The mobile ReportScreen presents 4 labeled sections in
/// the UI (Clinical History / Findings / Impression / Recommendation) and
/// composes clinical+findings+recommendation into [content] on submit,
/// mirroring the web app's own report-template convention.
class Report {
  final String id;
  final String studyId;
  final String radiologistId;
  final String content;
  final String? impression;
  final ReportStatus status;
  final int version;
  final DateTime? submittedAt;
  final DateTime createdAt;

  const Report({
    required this.id,
    required this.studyId,
    required this.radiologistId,
    required this.content,
    this.impression,
    required this.status,
    required this.version,
    this.submittedAt,
    required this.createdAt,
  });

  factory Report.fromJson(Map<String, dynamic> json) {
    return Report(
      id: json['id'] as String,
      studyId: json['studyId'] as String,
      radiologistId: json['radiologistId'] as String? ?? '',
      content: json['content'] as String? ?? '',
      impression: json['impression'] as String?,
      status: ReportStatus.fromJson(json['status'] as String? ?? 'DRAFT'),
      version: json['version'] as int? ?? 1,
      submittedAt: json['submittedAt'] != null
          ? DateTime.tryParse(json['submittedAt'] as String)
          : null,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

/// The 4 logical sections shown in the ReportScreen editor, matching the web
/// app's `lib/reportTemplates.ts` section keys.
class ReportSections {
  final String clinicalInformation;
  final String findings;
  final String impression;
  final String recommendation;

  const ReportSections({
    this.clinicalInformation = '',
    this.findings = '',
    this.impression = '',
    this.recommendation = '',
  });

  /// Composes clinical+findings+recommendation into the single `content`
  /// field the backend actually persists.
  String toContent() {
    final parts = <String>[];
    if (clinicalInformation.trim().isNotEmpty) {
      parts.add('Clinical Information:\n${clinicalInformation.trim()}');
    }
    if (findings.trim().isNotEmpty) {
      parts.add('Findings:\n${findings.trim()}');
    }
    if (recommendation.trim().isNotEmpty) {
      parts.add('Recommendation:\n${recommendation.trim()}');
    }
    return parts.join('\n\n');
  }
}
