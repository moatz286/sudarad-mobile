import 'package:dio/dio.dart';
import 'dio_client.dart';

/// A center or radiologist referenced on a [SecondOpinion] request.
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

/// The consulting radiologist's submitted second-opinion findings.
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

/// A paid second-opinion request: a center or radiologist asks another
/// radiologist to independently review a study for a fee.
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
  final String? paymentId;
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
    this.paymentId,
    this.requestedAt,
    this.acceptedAt,
    this.completedAt,
    this.expiresAt,
    this.requesterRating,
  });

  /// Whether this request has a fee and it hasn't been paid yet.
  bool get needsPayment => price != null && price! > 0 && paymentId == null;

  /// Whether a still-pending request has passed its response deadline
  /// (client-side derived; the backend is the source of truth for actually
  /// expiring/reassigning it).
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
      paymentId: json['paymentId'] as String?,
      requestedAt: json['requestedAt'] != null ? DateTime.tryParse(json['requestedAt'] as String) : null,
      acceptedAt: json['acceptedAt'] != null ? DateTime.tryParse(json['acceptedAt'] as String) : null,
      completedAt: json['completedAt'] != null ? DateTime.tryParse(json['completedAt'] as String) : null,
      expiresAt: json['expiresAt'] != null ? DateTime.tryParse(json['expiresAt'] as String) : null,
      requesterRating: json['requesterRating'] as int?,
    );
  }
}

/// Client for the `/second-opinion/*` endpoints.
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

  /// Center-admin: requests a paid second opinion on a study. If
  /// [offeredPrice] is set, dispatch to radiologists waits until the fee is
  /// paid ([PaymentsApi.initiateSecondOpinionPayment]).
  Future<SecondOpinion> request({
    required String studyId,
    String? originalReportId,
    String? reason,
    String? specificQuestions,
    String priority = 'NORMAL',
    double? offeredPrice,
    String? specificRadiologistId,
  }) async {
    final response = await _dio.post('/second-opinion/request', data: {
      'studyId': studyId,
      if (originalReportId != null) 'originalReportId': originalReportId,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
      if (specificQuestions != null && specificQuestions.isNotEmpty) 'specificQuestions': specificQuestions,
      'priority': priority,
      if (offeredPrice != null) 'offeredPrice': offeredPrice,
      if (specificRadiologistId != null) 'specificRadiologistId': specificRadiologistId,
    });
    return _parse(response);
  }

  /// Center-admin: second-opinion requests made by the caller's medical
  /// center.
  Future<List<SecondOpinion>> center({String? status}) async {
    final response = await _dio.get('/second-opinion/center', queryParameters: {
      if (status != null) 'status': status,
    });
    return _parseList(response);
  }

  /// Center-admin: cancels a request while it's still PENDING or ACCEPTED.
  Future<SecondOpinion> cancel(String id) async {
    final response = await _dio.patch('/second-opinion/$id/cancel');
    return _parse(response);
  }

  /// Center-admin: rates and leaves feedback on a COMPLETED request.
  Future<SecondOpinion> feedback(String id, {required int rating, String? comment}) async {
    final response = await _dio.post('/second-opinion/$id/feedback', data: {
      'rating': rating,
      if (comment != null && comment.isNotEmpty) 'feedback': comment,
    });
    return _parse(response);
  }

  /// Open second-opinion requests the current radiologist could accept.
  Future<List<SecondOpinion>> available() async {
    final response = await _dio.get('/second-opinion/available');
    return _parseList(response);
  }

  /// Second-opinion requests the current radiologist has accepted or
  /// completed.
  Future<List<SecondOpinion>> myOpinions() async {
    final response = await _dio.get('/second-opinion/my-opinions');
    return _parseList(response);
  }

  /// Fetches one request by id.
  Future<SecondOpinion> getById(String id) async {
    final response = await _dio.get('/second-opinion/$id');
    return _parse(response);
  }

  /// Accepts or declines a request, optionally with a message and/or a
  /// counter-offer price (the requester then decides whether to accept the
  /// counter-offer).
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

  /// Marks the accepted request as in-progress, once the radiologist opens
  /// the study to begin the review.
  Future<SecondOpinion> start(String id) async {
    final response = await _dio.patch('/second-opinion/$id/start');
    return _parse(response);
  }

  /// Submits the completed second-opinion report, closing out the request.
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
