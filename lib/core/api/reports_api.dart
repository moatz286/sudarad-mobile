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

  Future<Report> submit(String id) async {
    final response = await _dio.post('/reports/$id/submit');
    return Report.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }
}
