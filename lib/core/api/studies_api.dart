import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/study.dart';
import '../models/study_request.dart' show Modality;
import 'dio_client.dart';

class ViewerToken {
  final String accessToken;
  final String viewerUrl;
  final String? configUrl;
  final DateTime tokenExpiry;

  ViewerToken({
    required this.accessToken,
    required this.viewerUrl,
    this.configUrl,
    required this.tokenExpiry,
  });
}

class StudiesApi {
  final Dio _dio = DioClient.instance.dio;

  Future<List<Study>> centerStudies(String centerId) async {
    final response = await _dio.get('/studies/center/$centerId');
    final data = (response.data['data'] ?? response.data) as List;
    return _parseStudies(data);
  }

  Future<Study> getById(String id) async {
    final response = await _dio.get('/studies/$id');
    return Study.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Center admin (own center only) or system admin. Cascades: deletes the
  /// study's stored files (GCS/DICOM store) and all dependent records.
  Future<void> deleteStudy(String id) async {
    await _dio.delete('/studies/$id');
  }

  /// Only these fields are editable server-side — anything else in the
  /// request body is silently ignored by the backend's allow-list.
  Future<Study> update(
    String id, {
    String? patientName,
    String? patientId,
    int? patientAge,
    String? patientGender,
    String? description,
    Modality? modality,
    bool? isTumorCase,
  }) async {
    final response = await _dio.patch(
      '/studies/$id',
      data: {
        if (patientName != null) 'patientName': patientName,
        if (patientId != null) 'patientId': patientId,
        if (patientAge != null) 'patientAge': patientAge,
        if (patientGender != null) 'patientGender': patientGender,
        if (description != null) 'description': description,
        if (modality != null) 'modality': modality.toJson(),
        if (isTumorCase != null) 'isTumorCase': isTumorCase,
      },
    );
    return Study.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  Future<List<Study>> myStudies({StudyStatus? status}) async {
    final response = await _dio.get(
      '/studies/radiologist/my-studies',
      queryParameters: {if (status != null) 'status': status.toJson()},
    );
    final data = (response.data['data'] ?? response.data) as List;
    return _parseStudies(data);
  }

  Future<Study> claim(String id) async {
    final response = await _dio.post('/studies/$id/claim');
    // Unlike start()/complete(), the claim endpoint returns the StudyClaim
    // (with the Study nested under `study`), not the Study itself.
    final data = (response.data['data'] ?? response.data) as Map<String, dynamic>;
    return Study.fromJson(data['study'] as Map<String, dynamic>? ?? data);
  }

  Future<void> cancelClaim(String id, {String? reason}) async {
    await _dio.post(
      '/studies/$id/cancel-claim',
      data: {if (reason != null) 'reason': reason},
    );
  }

  Future<Study> start(String id) async {
    final response = await _dio.post('/studies/$id/start');
    return Study.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  Future<Study> complete(String id) async {
    final response = await _dio.post('/studies/$id/complete');
    return Study.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  Future<Map<String, dynamic>> dicomUrls(String id) async {
    final response = await _dio.get('/studies/$id/dicom-urls');
    return (response.data['data'] ?? response.data) as Map<String, dynamic>;
  }

  // ---- DICOM ingest/upload pipeline (used by the technician flows) ----

  /// POST /studies/auto-ingest — idempotent; does not require/validate a
  /// study request. Returns the backend study id.
  Future<String> autoIngest({
    required String studyInstanceUID,
    String? patientName,
    String? patientId,
    String? patientBirthDate,
    String? patientSex,
    String? modality,
    String? studyDate,
    String? studyTime,
    String? studyDescription,
    String? bodyPartExamined,
    String? institutionName,
    String source = 'mobile',
  }) async {
    final response = await _dio.post(
      '/studies/auto-ingest',
      data: {
        'studyInstanceUID': studyInstanceUID,
        if (patientName != null) 'patientName': patientName,
        if (patientId != null) 'patientId': patientId,
        if (patientBirthDate != null) 'patientBirthDate': patientBirthDate,
        if (patientSex != null) 'patientSex': patientSex,
        if (modality != null) 'modality': modality,
        if (studyDate != null) 'studyDate': studyDate,
        if (studyTime != null) 'studyTime': studyTime,
        if (studyDescription != null) 'studyDescription': studyDescription,
        if (bodyPartExamined != null) 'bodyPartExamined': bodyPartExamined,
        if (institutionName != null) 'institutionName': institutionName,
        'source': source,
      },
    );
    final data = response.data['data'] ?? response.data;
    return (data['id'] ?? data['studyId']) as String;
  }

  Future<String> uploadInit({
    required String studyId,
    required String fileName,
    required int fileSize,
    required int totalChunks,
  }) async {
    final response = await _dio.post(
      '/studies/$studyId/upload/init',
      data: {
        'fileName': fileName,
        'fileSize': fileSize,
        'totalChunks': totalChunks,
      },
    );
    final data = response.data['data'] ?? response.data;
    return (data['uploadSessionId'] ?? data['sessionId']) as String;
  }

  Future<void> uploadChunk({
    required String studyId,
    required String uploadSessionId,
    required int chunkIndex,
    required int totalChunks,
    required List<int> bytes,
  }) async {
    await _dio.post(
      '/studies/$studyId/upload/chunk',
      data: Stream.fromIterable([bytes]),
      options: Options(
        headers: {
          'Content-Type': 'application/octet-stream',
          'X-Upload-Session-Id': uploadSessionId,
          'X-Chunk-Index': chunkIndex.toString(),
          'X-Total-Chunks': totalChunks.toString(),
          Headers.contentLengthHeader: bytes.length,
        },
      ),
    );
  }

  Future<void> uploadChunkComplete({
    required String studyId,
    required String uploadSessionId,
    required String fileName,
  }) async {
    await _dio.post(
      '/studies/$studyId/upload/chunk/complete',
      data: {'uploadSessionId': uploadSessionId, 'fileName': fileName},
    );
  }

  Future<void> finalize(String studyId) async {
    await _dio.post('/studies/$studyId/finalize');
  }

  // ---- Viewer ----

  Future<ViewerToken> viewerToken(String studyId) async {
    final response = await _dio.get('/dicom/token/study/$studyId');
    final data =
        (response.data['data'] ?? response.data) as Map<String, dynamic>;
    return ViewerToken(
      accessToken: data['accessToken'] as String,
      viewerUrl: (data['viewerUrl'] ?? data['ohifViewerUrl']) as String,
      configUrl: data['configUrl'] as String?,
      // Backend sends a raw epoch-millisecond number here (dicom.controller.ts
      // getDicomTokenForStudy: `Date.now() + 3600000`), not an ISO string.
      tokenExpiry: DateTime.fromMillisecondsSinceEpoch(
        data['tokenExpiry'] as int,
      ),
    );
  }

  /// A 90-day API redirect link that resolves to the OHIF viewer — used to
  /// render a "scan to view images" QR code on the report document.
  Future<String> viewerQrUrl(String studyId) async {
    final response = await _dio.get('/studies/$studyId/viewer-qr');
    final data = response.data['data'] ?? response.data;
    return data['url'] as String;
  }

  /// The backend's `modality` column is a free-text string (no server-side
  /// enum), but `Study.fromJson` only accepts the 4 values the app's
  /// `Modality` enum knows about and throws otherwise. A single record with
  /// an unexpected modality (e.g. ingested from a real scanner type the app
  /// doesn't have a slot for yet) shouldn't take down the entire list, so
  /// malformed entries are skipped rather than propagating the throw.
  List<Study> _parseStudies(List data) {
    final studies = <Study>[];
    for (final e in data) {
      try {
        studies.add(Study.fromJson(e as Map<String, dynamic>));
      } catch (err) {
        debugPrint(
          'StudiesApi: skipping unparseable study ${e is Map ? e['id'] : '?'}: $err',
        );
      }
    }
    return studies;
  }
}
