import 'package:dio/dio.dart';
import '../models/report.dart';
import 'dio_client.dart';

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
}
