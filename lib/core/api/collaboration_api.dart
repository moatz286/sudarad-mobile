import 'package:dio/dio.dart';
import 'dio_client.dart';

class ConsultationParty {
  final String id;
  final String name;
  final List<String> specialization;

  ConsultationParty({required this.id, required this.name, this.specialization = const []});

  factory ConsultationParty.fromJson(Map<String, dynamic>? json) {
    if (json == null) return ConsultationParty(id: '', name: '');
    final user = json['user'] as Map<String, dynamic>?;
    final firstName = user?['firstName'] as String?;
    final lastName = user?['lastName'] as String?;
    final composedName = [firstName, lastName].where((e) => e != null && e.isNotEmpty).join(' ');
    return ConsultationParty(
      id: json['id'] as String? ?? '',
      name: composedName.isNotEmpty ? composedName : ((json['name'] as String?) ?? ''),
      specialization:
          (json['specialization'] as List?)?.map((e) => e as String).toList() ?? const [],
    );
  }
}

class ChatMessage {
  final String text;
  final DateTime sentAt;
  final String? radiologistId;
  final String? userId;

  ChatMessage({required this.text, required this.sentAt, this.radiologistId, this.userId});

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        text: json['text'] as String? ?? '',
        sentAt: DateTime.tryParse(json['sentAt'] as String? ?? '') ?? DateTime.now(),
        radiologistId: json['radiologistId'] as String?,
        userId: json['userId'] as String?,
      );
}

class Consultation {
  final String id;
  final String studyId;
  final String? studyModality;
  final ConsultationParty requestingRadiologist;
  final ConsultationParty consultingRadiologist;
  final String? message;
  final List<ChatMessage> chatMessages;
  final String? response;
  final bool isResolved;
  final int? consultationRating;
  final DateTime createdAt;
  final DateTime? resolvedAt;

  Consultation({
    required this.id,
    required this.studyId,
    this.studyModality,
    required this.requestingRadiologist,
    required this.consultingRadiologist,
    this.message,
    this.chatMessages = const [],
    this.response,
    required this.isResolved,
    this.consultationRating,
    required this.createdAt,
    this.resolvedAt,
  });

  factory Consultation.fromJson(Map<String, dynamic> json) {
    final study = json['study'] as Map<String, dynamic>?;
    return Consultation(
      id: json['id'] as String,
      studyId: (json['studyId'] as String?) ?? study?['id'] as String? ?? '',
      studyModality: study?['modality'] as String?,
      requestingRadiologist:
          ConsultationParty.fromJson(json['requestingRadiologist'] as Map<String, dynamic>?),
      consultingRadiologist:
          ConsultationParty.fromJson(json['consultingRadiologist'] as Map<String, dynamic>?),
      message: json['message'] as String?,
      chatMessages: (json['chatMessages'] as List?)
              ?.map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      response: json['response'] as String?,
      isResolved: json['isResolved'] as bool? ?? false,
      consultationRating: json['consultationRating'] as int?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      resolvedAt: json['resolvedAt'] != null ? DateTime.tryParse(json['resolvedAt'] as String) : null,
    );
  }
}

class CollaborationApi {
  final Dio _dio = DioClient.instance.dio;

  List<Consultation> _parseList(Response response) {
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => Consultation.fromJson(e as Map<String, dynamic>)).toList();
  }

  Consultation _parse(Response response) {
    final data = response.data['data'] ?? response.data;
    return Consultation.fromJson(data as Map<String, dynamic>);
  }

  Future<List<Consultation>> myConsultations({String? status, String? as}) async {
    final response = await _dio.get('/collaboration/consultations', queryParameters: {
      if (status != null) 'status': status,
      if (as != null) 'as': as,
    });
    return _parseList(response);
  }

  Future<List<Consultation>> studyConsultations(String studyId) async {
    final response = await _dio.get('/collaboration/consultations/study/$studyId');
    return _parseList(response);
  }

  Future<List<ConsultationParty>> availableConsultants({List<String>? specializations}) async {
    final response = await _dio.get('/collaboration/consultants/available', queryParameters: {
      if (specializations != null && specializations.isNotEmpty)
        'specializations': specializations.join(','),
    });
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => ConsultationParty.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Consultation> getById(String id) async {
    final response = await _dio.get('/collaboration/consultations/$id');
    return _parse(response);
  }

  Future<List<ChatMessage>> messages(String id) async {
    final response = await _dio.get('/collaboration/consultations/$id/messages');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => ChatMessage.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Consultation> requestConsultation({
    required String studyId,
    required String consultingRadiologistId,
    required String message,
    String? priority,
  }) async {
    final response = await _dio.post('/collaboration/consultations', data: {
      'studyId': studyId,
      'consultingRadiologistId': consultingRadiologistId,
      'message': message,
      if (priority != null) 'priority': priority,
    });
    return _parse(response);
  }

  Future<Consultation> respond(String id, {required String response, bool? isResolved}) async {
    final res = await _dio.patch('/collaboration/consultations/$id/respond', data: {
      'response': response,
      if (isResolved != null) 'isResolved': isResolved,
    });
    return _parse(res);
  }

  Future<ChatMessage> sendMessageRest(String id, String message) async {
    final response = await _dio.post('/collaboration/consultations/$id/messages', data: {
      'message': message,
    });
    final data = response.data['data'] ?? response.data;
    return ChatMessage.fromJson(data as Map<String, dynamic>);
  }

  Future<Consultation> resolve(String id) async {
    final response = await _dio.patch('/collaboration/consultations/$id/resolve');
    return _parse(response);
  }

  Future<Consultation> rate(String id, int rating) async {
    final response = await _dio.patch('/collaboration/consultations/$id/rate', data: {'rating': rating});
    return _parse(response);
  }
}
