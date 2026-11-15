import 'package:dio/dio.dart';
import '../models/report.dart';
import 'dio_client.dart';

/// A radiologist who has reported for a center, for the center reports
/// list's "filter by radiologist" dropdown.
class CenterRadiologistOption {
  final String id;
  final String name;

  CenterRadiologistOption({required this.id, required this.name});

  factory CenterRadiologistOption.fromJson(Map<String, dynamic> json) =>
      CenterRadiologistOption(id: json['id'] as String, name: json['name'] as String? ?? '');
}

/// One page of a server-paginated reports list.
class ReportPage {
  final List<Report> reports;
  final int total;
  final int page;
  final int totalPages;

  const ReportPage({
    required this.reports,
    required this.total,
    required this.page,
    required this.totalPages,
  });
}

/// Client for the `/reports/*` endpoints — report drafting, submission, and
/// (for center admins) approval.
class ReportsApi {
  final Dio _dio = DioClient.instance.dio;

  /// Report(s) for a study. Normalizes the backend's response, which may
  /// come back as either a single report object or a list.
  Future<List<Report>> byStudy(String studyId) async {
    final response = await _dio.get('/reports/study/$studyId');
    final data = response.data['data'] ?? response.data;
    final list = data is List ? data : [data];
    return list.map((e) => Report.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Reports authored by the current radiologist.
  Future<List<Report>> my() async {
    final response = await _dio.get('/reports/my');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => Report.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Center-admin only: reports across every study belonging to the caller's
  /// center.
  Future<List<Report>> center() async {
    final response = await _dio.get('/reports/center');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => Report.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Server-side filtered + paginated list, mirroring the web reports page.
  /// [endpoint] is `/reports/my` (radiologist) or `/reports/center` (center
  /// admin). Dates are `yyyy-MM-dd`.
  Future<ReportPage> list(
    String endpoint, {
    ReportStatus? status,
    String? radiologistId,
    String? modality,
    String? startDate,
    String? endDate,
    bool archived = false,
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _dio.get(endpoint, queryParameters: {
      'page': page,
      'limit': limit,
      if (status != null) 'status': status.toJson(),
      if (radiologistId != null) 'radiologistId': radiologistId,
      if (modality != null && modality.isNotEmpty) 'modality': modality,
      if (startDate != null) 'startDate': startDate,
      if (endDate != null) 'endDate': endDate,
      if (archived) 'archived': 'true',
    });
    final body = response.data;
    final raw = body is Map ? (body['data'] ?? const []) : body;
    final reports = (raw as List)
        .map((e) => Report.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = body is Map ? body['meta'] as Map<String, dynamic>? : null;
    return ReportPage(
      reports: reports,
      total: (meta?['total'] as num?)?.toInt() ?? reports.length,
      page: (meta?['page'] as num?)?.toInt() ?? page,
      totalPages: (meta?['totalPages'] as num?)?.toInt() ?? 1,
    );
  }

  /// Fetches one report by id.
  Future<Report> getById(String id) async {
    final response = await _dio.get('/reports/$id');
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Center-admin only: approves a FINAL report, which also marks its study
  /// COMPLETED server-side.
  Future<Report> approve(String id) async {
    final response = await _dio.post('/reports/$id/approve');
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Creates a draft report directly as the assigned radiologist.
  Future<Report> create({
    required String studyId,
    required String content,
    String? impression,
  }) async {
    final response = await _dio.post('/reports', data: {
      'studyId': studyId,
      'content': content,
      if (impression != null) 'impression': impression,
    });
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Updates a draft report's content/impression before submission.
  Future<Report> update(
    String id, {
    String? content,
    String? impression,
  }) async {
    final response = await _dio.patch('/reports/$id', data: {
      if (content != null) 'content': content,
      if (impression != null) 'impression': impression,
    });
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Registrar-only: creates a preliminary report pending the supervising
  /// specialist's approval. Distinct from [create], which is the direct
  /// radiologist flow — this hits a separate backend endpoint.
  Future<Report> createRegistrar({
    required String studyId,
    required String content,
    String? impression,
  }) async {
    final response = await _dio.post('/reports/registrar', data: {
      'studyId': studyId,
      'content': content,
      if (impression != null) 'impression': impression,
    });
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Finalizes a draft report, moving it to `FINAL` status. For a
  /// registrar-authored report ([createRegistrar]) this is what puts it in
  /// front of the supervising specialist for approval; for a direct
  /// radiologist report it's the terminal state.
  Future<Report> submit(String id) async {
    final response = await _dio.post('/reports/$id/submit');
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Creates a new DRAFT report starting from an existing (already
  /// FINAL/approved) report's content, marking the original AMENDED and
  /// linking back to it. [fields] only needs to carry what's changing —
  /// anything omitted carries over from the original. Radiologist-owner only.
  Future<Report> amend(String id, {String? content, String? impression}) async {
    final response = await _dio.post('/reports/$id/amend', data: {
      if (content != null) 'content': content,
      if (impression != null) 'impression': impression,
    });
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Center-admin only: hides a report from the default reports list.
  /// Reversible — never deletes the row or changes the report's status.
  Future<Report> archive(String id) async {
    final response = await _dio.post('/reports/$id/archive');
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Undoes [archive].
  Future<Report> unarchive(String id) async {
    final response = await _dio.post('/reports/$id/unarchive');
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Radiologists who've reported for the caller's center — powers the
  /// center reports list's "filter by radiologist" dropdown.
  Future<List<CenterRadiologistOption>> centerRadiologistOptions() async {
    final response = await _dio.get('/reports/center/radiologists');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => CenterRadiologistOption.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// A patient's prior FINAL tumor-case reports (continuity of care).
  /// Radiologist only, and (per the backend) only usable while the caller
  /// has an active claim on a tumor-flagged study for this same patient.
  Future<List<Report>> tumorHistory(String patientId) async {
    final response = await _dio.get('/reports/tumor-history/$patientId');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => Report.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Uploads a PDF, DOCX or TXT file and returns the plain text the backend
  /// extracted from it (nothing is stored), to pre-fill a report template.
  /// A scanned/image-only PDF is rejected by the backend with a readable
  /// message (HTTP 422).
  Future<String> extractTemplateText(String filePath) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
    });
    final response =
        await _dio.post('/report-templates/extract-text', data: formData);
    final data = response.data['data'] ?? response.data;
    return (data['text'] as String?) ?? '';
  }
}
