import 'package:dio/dio.dart';
import 'dio_client.dart';

/// Fixed modality options for templates — matches web's TemplateModal
/// select, which is broader than the backend's Study modality enum since
/// templates are a personal radiologist convenience, not tied to a real study.
const List<String> reportTemplateModalities = [
  'CT',
  'MRI',
  'X-Ray',
  'Ultrasound',
  'PET',
  'SPECT',
  'Mammography',
  'Fluoroscopy',
  'Angiography',
  'Other',
];

/// A radiologist's saved report boilerplate for a given modality, insertable
/// into a new report to speed up drafting.
class ReportTemplate {
  final String id;
  final String title;
  final String modality;
  final String? modalitySubtype;
  final String? content;
  final String? impression;
  final bool isDefault;
  final DateTime createdAt;
  final DateTime updatedAt;

  ReportTemplate({
    required this.id,
    required this.title,
    required this.modality,
    this.modalitySubtype,
    this.content,
    this.impression,
    required this.isDefault,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ReportTemplate.fromJson(Map<String, dynamic> json) => ReportTemplate(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        modality: json['modality'] as String? ?? '',
        modalitySubtype: json['modalitySubtype'] as String?,
        content: json['content'] as String?,
        impression: json['impression'] as String?,
        isDefault: json['isDefault'] as bool? ?? false,
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
}

/// Radiologist-only personal report templates (`/report-templates`).
class ReportTemplatesApi {
  final Dio _dio = DioClient.instance.dio;

  /// All of the current radiologist's saved templates.
  Future<List<ReportTemplate>> list() async {
    final response = await _dio.get('/report-templates');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => ReportTemplate.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Saves a new template.
  Future<ReportTemplate> create({
    required String title,
    required String modality,
    String? modalitySubtype,
    String? content,
    String? impression,
    bool? isDefault,
  }) async {
    final response = await _dio.post('/report-templates', data: {
      'title': title,
      'modality': modality,
      if (modalitySubtype != null) 'modalitySubtype': modalitySubtype,
      if (content != null) 'content': content,
      if (impression != null) 'impression': impression,
      if (isDefault != null) 'isDefault': isDefault,
    });
    return ReportTemplate.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Partially updates an existing template.
  Future<ReportTemplate> update(
    String id, {
    String? title,
    String? modality,
    String? modalitySubtype,
    String? content,
    String? impression,
    bool? isDefault,
  }) async {
    final response = await _dio.patch('/report-templates/$id', data: {
      if (title != null) 'title': title,
      if (modality != null) 'modality': modality,
      if (modalitySubtype != null) 'modalitySubtype': modalitySubtype,
      if (content != null) 'content': content,
      if (impression != null) 'impression': impression,
      if (isDefault != null) 'isDefault': isDefault,
    });
    return ReportTemplate.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Deletes a saved template.
  Future<void> delete(String id) async {
    await _dio.delete('/report-templates/$id');
  }
}
