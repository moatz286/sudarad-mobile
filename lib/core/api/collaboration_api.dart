import 'package:dio/dio.dart';
import 'dio_client.dart';

/// A radiologist on one side of a [Consultation] (requester or consultant).
class ConsultationParty {
  final String id;
  final String name;
  final List<String> specialization;

  /// The account (user) id behind this radiologist, when the API sent it.
  final String? userId;

  ConsultationParty({required this.id, required this.name, this.specialization = const [], this.userId});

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
      userId: user?['id'] as String?,
    );
  }
}

/// A single chat message within a [Consultation], sent either over REST
/// ([CollaborationApi.sendMessageRest]) or the realtime socket
/// ([CollaborationSocketService]).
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

/// A radiologist-to-radiologist consultation request on a study, with its
/// chat thread and (once answered) response/rating.
class Consultation {
  final String id;
  final String studyId;
  final String? studyModality;
  final String? studyDescription;
  final String? centerName;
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
    this.studyDescription,
    this.centerName,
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
      studyDescription: study?['description'] as String?,
      centerName: (study?['center'] as Map<String, dynamic>?)?['name'] as String?,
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

/// Client for the `/collaboration/*` REST endpoints (consultation
/// lifecycle). Realtime delivery of new messages/updates is handled
/// separately by [CollaborationSocketService]; this class covers listing,
/// fetching, creating, and responding to consultations.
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

  /// Consultations involving the current radiologist, optionally filtered
  /// by [status] and by role ([as] = e.g. `'requester'`/`'consultant'`).
  Future<List<Consultation>> myConsultations({String? status, String? as}) async {
    final response = await _dio.get('/collaboration/consultations', queryParameters: {
      'status': ?status,
      'as': ?as,
    });
    return _parseList(response);
  }

  /// All consultations that have been raised on a given study.
  Future<List<Consultation>> studyConsultations(String studyId) async {
    final response = await _dio.get('/collaboration/consultations/study/$studyId');
    return _parseList(response);
  }

  /// Radiologists eligible to be asked for a consultation, optionally
  /// narrowed to those matching any of [specializations].
  Future<List<ConsultationParty>> availableConsultants({List<String>? specializations}) async {
    final response = await _dio.get('/collaboration/consultants/available', queryParameters: {
      if (specializations != null && specializations.isNotEmpty)
        'specializations': specializations.join(','),
    });
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => ConsultationParty.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Fetches one consultation by id.
  Future<Consultation> getById(String id) async {
    final response = await _dio.get('/collaboration/consultations/$id');
    return _parse(response);
  }

  /// Full chat history for a consultation (used to hydrate the chat screen
  /// before the socket connection takes over for new messages).
  Future<List<ChatMessage>> messages(String id) async {
    final response = await _dio.get('/collaboration/consultations/$id/messages');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => ChatMessage.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Opens a new consultation request on a study, addressed to a specific
  /// consultant.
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
      'priority': ?priority,
    });
    return _parse(response);
  }

  /// The consultant's substantive answer to the request; optionally marks
  /// the consultation resolved in the same call.
  Future<Consultation> respond(String id, {required String response, bool? isResolved}) async {
    final res = await _dio.patch('/collaboration/consultations/$id/respond', data: {
      'response': response,
      'isResolved': ?isResolved,
    });
    return _parse(res);
  }

  /// Sends a chat message over REST rather than the socket — used as a
  /// fallback when [CollaborationSocketService] isn't connected. The backend
  /// answers with the updated consultation (not a bare message), so that is
  /// what is returned; its last chat message is the one just sent.
  Future<Consultation> sendMessageRest(String id, String message) async {
    final response = await _dio.post('/collaboration/consultations/$id/messages', data: {
      'message': message,
    });
    return _parse(response);
  }

  /// Marks a consultation resolved without adding a new response.
  Future<Consultation> resolve(String id) async {
    final response = await _dio.patch('/collaboration/consultations/$id/resolve');
    return _parse(response);
  }

  /// The requester rates the consultant's response (1-5).
  Future<Consultation> rate(String id, int rating) async {
    final response = await _dio.patch('/collaboration/consultations/$id/rate', data: {'rating': rating});
    return _parse(response);
  }
}
