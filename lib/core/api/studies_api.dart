import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/study.dart';
import '../models/study_request.dart' show Modality, PatientIdType;
import 'dio_client.dart';

/// Short-lived credentials for opening the OHIF DICOM viewer for one study.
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

/// Client for the `/studies/*` endpoints — study CRUD, the radiologist
/// claim/start/complete lifecycle, the DICOM viewer, and the chunked
/// upload pipeline used by the technician DICOM-receive/USB-import flows
/// (see [UploadService], which drives these upload methods in sequence).
class StudiesApi {
  final Dio _dio = DioClient.instance.dio;

  /// All studies belonging to a center.
  Future<List<Study>> centerStudies(String centerId) async {
    final response = await _dio.get('/studies/center/$centerId');
    final data = (response.data['data'] ?? response.data) as List;
    return _parseStudies(data);
  }

  /// Fetches one study by id.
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

  /// Cancels a study without deleting it — status becomes CANCELLED, but
  /// (unlike [deleteStudy]) dependent records stay intact for audit, and
  /// any active claim is deactivated (the radiologist is notified) without
  /// reopening the study to the pool. Fails if already COMPLETED/CANCELLED.
  Future<Study> cancelStudy(String id, {required String reason}) async {
    final response = await _dio.post('/studies/$id/cancel', data: {'reason': reason});
    return Study.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// A patient's prior completed tumor-case studies, each with its latest
  /// FINAL report's findings/impression — for continuity of care. Radiologist
  /// only, and (per the backend) only usable while the caller has an active
  /// claim on a tumor-flagged study for this same patient.
  Future<List<Map<String, dynamic>>> tumorHistory(String patientId) async {
    final response = await _dio.get('/studies/tumor-history/$patientId');
    final data = (response.data['data'] ?? response.data) as List;
    return data.cast<Map<String, dynamic>>();
  }

  /// Only these fields are editable server-side — anything else in the
  /// request body is silently ignored by the backend's allow-list.
  Future<Study> update(
    String id, {
    String? patientName,
    String? patientId,
    int? patientAge,
    String? patientGender,
    PatientIdType? patientIdType,
    String? guardianRelationship,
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
        if (patientIdType != null) 'patientIdType': patientIdType.toJson(),
        if (guardianRelationship != null) 'guardianRelationship': guardianRelationship,
        if (description != null) 'description': description,
        if (modality != null) 'modality': modality.toJson(),
        if (isTumorCase != null) 'isTumorCase': isTumorCase,
      },
    );
    return Study.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Studies assigned to (claimed by) the current radiologist, optionally
  /// filtered by [status].
  Future<List<Study>> myStudies({StudyStatus? status}) async {
    final response = await _dio.get(
      '/studies/radiologist/my-studies',
      queryParameters: {if (status != null) 'status': status.toJson()},
    );
    final data = (response.data['data'] ?? response.data) as List;
    return _parseStudies(data);
  }

  /// Claims an available study for the current radiologist to report on.
  Future<Study> claim(String id) async {
    final response = await _dio.post('/studies/$id/claim');
    // Unlike start()/complete(), the claim endpoint returns the StudyClaim
    // (with the Study nested under `study`), not the Study itself.
    final data = (response.data['data'] ?? response.data) as Map<String, dynamic>;
    return Study.fromJson(data['study'] as Map<String, dynamic>? ?? data);
  }

  /// Releases a previously-claimed study back into the available pool.
  Future<void> cancelClaim(String id, {String? reason}) async {
    await _dio.post(
      '/studies/$id/cancel-claim',
      data: {if (reason != null) 'reason': reason},
    );
  }

  /// Pushes a claimed study's deadline out by the radiologist's
  /// contract-type extension window. One-time use per claim — fails if
  /// already used, or if the radiologist's contract type grants no
  /// extension (only Flexible/Fixed contracts do).
  Future<Study> extendDeadline(String id) async {
    final response = await _dio.post('/studies/$id/extend-deadline');
    return Study.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Marks a claimed study as in-progress (radiologist has opened it to
  /// begin reading).
  Future<Study> start(String id) async {
    final response = await _dio.post('/studies/$id/start');
    return Study.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Marks a study's reading complete (its report should already be
  /// submitted/approved by this point).
  Future<Study> complete(String id) async {
    final response = await _dio.post('/studies/$id/complete');
    return Study.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Raw DICOM file/series URLs for a study, for cases that need direct
  /// access rather than going through the OHIF viewer token flow.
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

  /// Opens a chunked-upload session for one file within [studyId], declaring
  /// its total size/chunk count upfront. Returns the session id to pass to
  /// [uploadChunk]/[uploadChunkComplete].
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

  /// Uploads one raw chunk as `application/octet-stream`, identified by
  /// [uploadSessionId]/[chunkIndex] in headers rather than a multipart body
  /// — cheaper than multipart for many small sequential chunks. [UploadService]
  /// calls this once per [kChunkSizeBytes]-sized chunk, with its own retry
  /// logic around failures.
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

  /// Tells the backend all chunks for one file have been sent, so it can
  /// reassemble/validate the file server-side.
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

  /// Closes out the study's upload once every file has been sent via
  /// [uploadChunkComplete], making it visible/available server-side.
  Future<void> finalize(String studyId) async {
    await _dio.post('/studies/$studyId/finalize');
  }

  // ---- Viewer ----

  /// Requests a short-lived [ViewerToken] to open the OHIF viewer for a
  /// study.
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
