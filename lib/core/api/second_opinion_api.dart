import 'package:dio/dio.dart';
import 'dio_client.dart';

class SecondOpinionParty {
  final String? id;
  final String name;

  SecondOpinionParty({this.id, required this.name});

  factory SecondOpinionParty.fromJson(Map<String, dynamic>? json) {
    if (json == null) return SecondOpinionParty(name: '');
    final firstName = json['firstName'] as String?;
    final lastName = json['lastName'] as String?;
    final composedName = [firstName, lastName].where((e) => e != null && e.isNotEmpty).join(' ');
    return SecondOpinionParty(
      id: json['id'] as String?,
      name: (json['name'] as String?) ?? (composedName.isNotEmpty ? composedName : ''),
    );
  }
}

class SecondOpinionReport {
  final String? id;
  final String? content;
  final String? impression;
  final String? agreement;
  final int? confidenceLevel;
  final DateTime? submittedAt;

  SecondOpinionReport({
    this.id,
    this.content,
    this.impression,
    this.agreement,
    this.confidenceLevel,
    this.submittedAt,
  });

  factory SecondOpinionReport.fromJson(Map<String, dynamic> json) => SecondOpinionReport(
        id: json['id'] as String?,
        content: json['content'] as String?,
        impression: json['impression'] as String?,
        agreement: json['agreement'] as String?,
        confidenceLevel: json['confidenceLevel'] as int?,
        submittedAt:
            json['submittedAt'] != null ? DateTime.tryParse(json['submittedAt'] as String) : null,
      );
}

class SecondOpinion {
  final String id;
  final String studyId;
  final String? studyInstanceUID;
  final String? modality;
  final String status;
  final String priority;
  final String? reason;
  final String? specificQuestions;
  final SecondOpinionParty requestingCenter;
  final SecondOpinionParty requestedBy;
  final SecondOpinionParty? assignedRadiologist;
  final SecondOpinionReport? report;
  final double? price;
  final DateTime? requestedAt;
  final DateTime? acceptedAt;
  final DateTime? completedAt;
  final DateTime? expiresAt;
  final int? requesterRating;

  SecondOpinion({
    required this.id,
    required this.studyId,
    this.studyInstanceUID,
    this.modality,
    required this.status,
    required this.priority,
    this.reason,
    this.specificQuestions,
    required this.requestingCenter,
    required this.requestedBy,
    this.assignedRadiologist,
    this.report,
    this.price,
    this.requestedAt,
    this.acceptedAt,
    this.completedAt,
    this.expiresAt,
    this.requesterRating,
  });

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!) && status == 'PENDING';

  factory SecondOpinion.fromJson(Map<String, dynamic> json) {
    final study = json['study'] as Map<String, dynamic>?;
    final center = (json['requestingCenter'] ?? study?['center']) as Map<String, dynamic>?;
    final reportJson = (json['secondOpinionReport'] ?? json['report']) as Map<String, dynamic>?;
    return SecondOpinion(
      id: json['id'] as String,
      studyId: (json['studyId'] as String?) ?? study?['id'] as String? ?? '',
      studyInstanceUID: (json['studyInstanceUID'] as String?) ?? study?['studyInstanceUID'] as String?,
      modality: study?['modality'] as String?,
      status: json['status'] as String? ?? 'PENDING',
      priority: json['priority'] as String? ?? 'NORMAL',
      reason: json['reason'] as String?,
      specificQuestions: json['specificQuestions'] as String?,
      requestingCenter: SecondOpinionParty.fromJson(center),
      requestedBy: SecondOpinionParty.fromJson(json['requestedBy'] as Map<String, dynamic>?),
      assignedRadiologist: json['assignedRadiologist'] != null
          ? SecondOpinionParty.fromJson(json['assignedRadiologist'] as Map<String, dynamic>)
          : null,
      report: reportJson != null ? SecondOpinionReport.fromJson(reportJson) : null,
      price: (json['price'] as num?)?.toDouble(),
      requestedAt: json['requestedAt'] != null ? DateTime.tryParse(json['requestedAt'] as String) : null,
      acceptedAt: json['acceptedAt'] != null ? DateTime.tryParse(json['acceptedAt'] as String) : null,
      completedAt: json['completedAt'] != null ? DateTime.tryParse(json['completedAt'] as String) : null,
      expiresAt: json['expiresAt'] != null ? DateTime.tryParse(json['expiresAt'] as String) : null,
      requesterRating: json['requesterRating'] as int?,
    );
  }
}

class SecondOpinionApi {
  final Dio _dio = DioClient.instance.dio;

  SecondOpinion _parse(Response response) {
    final data = response.data['data'] ?? response.data;
    return SecondOpinion.fromJson(data as Map<String, dynamic>);
  }

  List<SecondOpinion> _parseList(Response response) {
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => SecondOpinion.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<SecondOpinion>> available() async {
    final response = await _dio.get('/second-opinion/available');
    return _parseList(response);
  }

  Future<List<SecondOpinion>> myOpinions() async {
    final response = await _dio.get('/second-opinion/my-opinions');
    return _parseList(response);
  }

  Future<SecondOpinion> getById(String id) async {
    final response = await _dio.get('/second-opinion/$id');
    return _parse(response);
  }

  Future<SecondOpinion> respond(
    String id, {
    required bool accept,
    String? message,
    double? counterOffer,
  }) async {
    final response = await _dio.post('/second-opinion/$id/respond', data: {
      'accept': accept,
      if (message != null && message.isNotEmpty) 'message': message,
      if (counterOffer != null) 'counterOffer': counterOffer,
    });
    return _parse(response);
  }

  Future<SecondOpinion> start(String id) async {
    final response = await _dio.patch('/second-opinion/$id/start');
    return _parse(response);
  }

  Future<SecondOpinion> submit(
    String id, {
    required String content,
    String? impression,
    String? agreement,
    int? confidenceLevel,
    String? recommendations,
  }) async {
    final response = await _dio.post('/second-opinion/$id/submit', data: {
      'content': content,
      if (impression != null && impression.isNotEmpty) 'impression': impression,
      if (agreement != null) 'agreement': agreement,
      if (confidenceLevel != null) 'confidenceLevel': confidenceLevel,
      if (recommendations != null && recommendations.isNotEmpty) 'recommendations': recommendations,
    });
    return _parse(response);
  }
}
