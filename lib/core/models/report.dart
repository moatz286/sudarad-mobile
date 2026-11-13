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
  final DateTime? archivedAt;
  final String? registrarId;
  final String? specialistApproval;
  final String? specialistApprovalNote;
  final Map<String, dynamic>? metadata;

  // Denormalized fields parsed from the nested `study`/`study.center`/
  // `radiologist.user` relations that list endpoints (e.g. /reports/my,
  // /reports/center) include but single-report endpoints may omit — all
  // nullable since not every caller needs or receives them.
  final String? patientName;
  final String? modality;
  final String? centerName;
  final String? radiologistName;
  final String? radiologistLicenseNumber;
  final List<String> radiologistSpecialization;
  final String? radiologistSignatureUrl;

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
    this.archivedAt,
    this.registrarId,
    this.specialistApproval,
    this.specialistApprovalNote,
    this.metadata,
    this.patientName,
    this.modality,
    this.centerName,
    this.radiologistName,
    this.radiologistLicenseNumber,
    this.radiologistSpecialization = const [],
    this.radiologistSignatureUrl,
  });

  DateTime? get approvedAt {
    final raw = metadata?['approvedAt'] as String?;
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  factory Report.fromJson(Map<String, dynamic> json) {
    final study = json['study'] as Map<String, dynamic>?;
    final center = study?['center'] as Map<String, dynamic>?;
    final radiologist = json['radiologist'] as Map<String, dynamic>?;
    final radiologistUser = radiologist?['user'] as Map<String, dynamic>?;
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
      archivedAt: json['archivedAt'] != null ? DateTime.tryParse(json['archivedAt'] as String) : null,
      registrarId: json['registrarId'] as String?,
      specialistApproval: json['specialistApproval'] as String?,
      specialistApprovalNote: json['specialistApprovalNote'] as String?,
      metadata: json['metadata'] as Map<String, dynamic>?,
      patientName: study?['patientName'] as String?,
      modality: study?['modality'] as String?,
      centerName: center?['name'] as String?,
      radiologistName: radiologistUser != null
          ? '${radiologistUser['firstName'] ?? ''} ${radiologistUser['lastName'] ?? ''}'.trim()
          : null,
      radiologistLicenseNumber: radiologist?['licenseNumber'] as String?,
      radiologistSpecialization:
          (radiologist?['specialization'] as List?)?.cast<String>() ?? const [],
      radiologistSignatureUrl: radiologist?['signatureUrl'] as String?,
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

  /// Splits stored report text back into the four editor sections. Accepts
  /// both this app's layout (`Findings:` on its own line) and the web
  /// template layout (`Findings: text` inline). Text with no recognised
  /// headings is treated as findings. A non-empty [impression] (the separate
  /// backend field) wins over an `Impression:` heading inside [content].
  static ReportSections parse(String content, {String? impression}) {
    final re = RegExp(
      r'^(Clinical Information|Findings|Impression|Recommendation):[ \t]*',
      multiLine: true,
      caseSensitive: false,
    );
    final matches = re.allMatches(content).toList();
    final explicitImpression = impression?.trim() ?? '';
    if (matches.isEmpty) {
      return ReportSections(findings: content.trim(), impression: explicitImpression);
    }
    final pre = content.substring(0, matches.first.start).trim();
    final byKey = <String, String>{};
    for (var i = 0; i < matches.length; i++) {
      final end = i + 1 < matches.length ? matches[i + 1].start : content.length;
      final text = content.substring(matches[i].end, end).trim();
      final key = matches[i].group(1)!.toLowerCase();
      byKey[key] = byKey.containsKey(key) ? '${byKey[key]}\n$text' : text;
    }
    return ReportSections(
      clinicalInformation: byKey['clinical information'] ?? '',
      findings: [pre, byKey['findings'] ?? ''].where((e) => e.isNotEmpty).join('\n\n'),
      impression: explicitImpression.isNotEmpty ? explicitImpression : (byKey['impression'] ?? ''),
      recommendation: byKey['recommendation'] ?? '',
    );
  }
}
