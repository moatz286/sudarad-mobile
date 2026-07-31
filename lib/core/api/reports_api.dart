import 'package:dio/dio.dart';
import '../models/report.dart';
import 'dio_client.dart';

class ReportsApi {
  final Dio _dio = DioClient.instance.dio;

  Future<List<Report>> byStudy(String studyId) async {
    final response = await _dio.get('/reports/study/$studyId');
    final data = response.data['data'] ?? response.data;
    final list = data is List ? data : [data];
    return list.map((e) => Report.fromJson(e as Map<String, dynamic>)).toList();
  }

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

  Future<Report> submit(String id) async {
    final response = await _dio.post('/reports/$id/submit');
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }
}
