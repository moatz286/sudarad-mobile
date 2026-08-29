import 'package:dio/dio.dart';
import 'dio_client.dart';

/// A referring-doctor consultation thread attached to a finalized [reportId]
/// — lets the ordering doctor ask the reporting radiologist follow-up
/// questions about a report.
class ConsultSession {
  final String id;
  final String doctorName;
  final String? doctorEmail;
  final bool isActive;
  final String reportId;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  ConsultSession({
    required this.id,
    required this.doctorName,
    this.doctorEmail,
    required this.isActive,
    required this.reportId,
    this.createdAt,
    this.updatedAt,
  });

  factory ConsultSession.fromJson(Map<String, dynamic> json) => ConsultSession(
        id: json['id'] as String,
        doctorName: json['doctorName'] as String? ?? 'Doctor',
        doctorEmail: json['doctorEmail'] as String?,
        isActive: json['isActive'] as bool? ?? true,
        reportId: json['reportId'] as String? ?? '',
        createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'] as String) : null,
        updatedAt: json['updatedAt'] != null ? DateTime.tryParse(json['updatedAt'] as String) : null,
      );
}

/// One message in a [ConsultSession] thread, from either the doctor or the
/// radiologist, optionally carrying an attached file.
class ConsultMessage {
  final String id;
  final String senderType;
  final String senderId;
  final String text;
  final DateTime sentAt;
  final String? fileUrl;
  final String? fileName;
  final String? fileMimeType;

  ConsultMessage({
    required this.id,
    required this.senderType,
    required this.senderId,
    required this.text,
    required this.sentAt,
    this.fileUrl,
    this.fileName,
    this.fileMimeType,
  });

  bool get isImage => fileMimeType?.startsWith('image/') ?? false;
  bool get isFromRadiologist => senderType == 'radiologist';

  factory ConsultMessage.fromJson(Map<String, dynamic> json) => ConsultMessage(
        id: json['id'] as String? ?? '',
        senderType: json['senderType'] as String? ?? 'doctor',
        senderId: json['senderId'] as String? ?? '',
        text: json['text'] as String? ?? '',
        sentAt: DateTime.tryParse(json['sentAt'] as String? ?? '') ?? DateTime.now(),
        fileUrl: json['fileUrl'] as String?,
        fileName: json['fileName'] as String?,
        fileMimeType: json['fileMimeType'] as String?,
      );
}

/// A [ConsultSession] together with its full message history.
class ConsultSessionDetail {
  final ConsultSession session;
  final List<ConsultMessage> messages;

  ConsultSessionDetail({required this.session, required this.messages});

  factory ConsultSessionDetail.fromJson(Map<String, dynamic> json) => ConsultSessionDetail(
        session: ConsultSession.fromJson(json),
        messages: (json['messages'] as List?)
                ?.map((e) => ConsultMessage.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}

/// Client for the `/doctor-consult/*` endpoints (radiologist side of a
/// referring-doctor consultation thread).
class DoctorConsultApi {
  final Dio _dio = DioClient.instance.dio;

  /// All consult sessions where the current radiologist is the respondent.
  Future<List<ConsultSession>> mySessions() async {
    final response = await _dio.get('/doctor-consult/my-sessions');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => ConsultSession.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// One session with its full message thread.
  Future<ConsultSessionDetail> getSession(String id) async {
    final response = await _dio.get('/doctor-consult/session/$id');
    final data = response.data['data'] ?? response.data;
    return ConsultSessionDetail.fromJson(data as Map<String, dynamic>);
  }

  /// Sends a text reply from the radiologist into the thread.
  Future<ConsultMessage> reply(String id, String text) async {
    final response = await _dio.post('/doctor-consult/session/$id/reply', data: {'text': text});
    final data = response.data['data'] ?? response.data;
    return ConsultMessage.fromJson(data as Map<String, dynamic>);
  }

  /// Sends a reply with an attached file (e.g. an annotated image) instead
  /// of/alongside text.
  Future<ConsultMessage> uploadReply(String id, String filePath) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
    });
    final response = await _dio.post('/doctor-consult/session/$id/upload-reply', data: formData);
    final data = response.data['data'] ?? response.data;
    return ConsultMessage.fromJson(data as Map<String, dynamic>);
  }

  /// The shareable web URL a referring doctor uses to open the consult
  /// thread for a given report (sent to the doctor outside the app, e.g.
  /// by SMS/email).
  Future<String> getConsultUrl(String reportId) async {
    final response = await _dio.get('/doctor-consult/url/$reportId');
    final data = response.data['data'] ?? response.data;
    return data['url'] as String;
  }
}
