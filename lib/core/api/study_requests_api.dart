import 'dart:io';
import 'package:dio/dio.dart';
import '../models/study_request.dart';
import 'dio_client.dart';

/// Patient fields resolved from a scanned SudaCare QR — the same shape the
/// create-request form's OCR flow already fills in (see
/// StudyRequestsApi.qrLookup), just from a faster/more accurate source.
class QrLookupResult {
  final String patientId;
  final String patientName;
  final PatientIdType patientIdType;
  final String? guardianRelationship;
  final int? patientAge;
  final String? patientGender;

  QrLookupResult({
    required this.patientId,
    required this.patientName,
    required this.patientIdType,
    this.guardianRelationship,
    this.patientAge,
    this.patientGender,
  });

  factory QrLookupResult.fromJson(Map<String, dynamic> json) => QrLookupResult(
        patientId: json['patientId'] as String,
        patientName: json['patientName'] as String,
        patientIdType: PatientIdType.fromJson(json['patientIdType'] as String? ?? 'NATIONAL_ID'),
        guardianRelationship: json['guardianRelationship'] as String?,
        patientAge: json['patientAge'] as int?,
        patientGender: json['patientGender'] as String?,
      );
}

/// What the backend read off a payment receipt photo (see
/// [StudyRequestsApi.scanReceipt]).
class ReceiptScan {
  /// Every date found on the receipt, as `YYYY-MM-DD`.
  final List<String> dates;

  /// The receipt's date if it equals today (Africa/Khartoum), else null.
  final String? todayMatch;

  /// Numbers that could be the amount paid, best guess first.
  final List<num> amountCandidates;
  final num? suggestedAmount;

  const ReceiptScan({
    required this.dates,
    required this.todayMatch,
    required this.amountCandidates,
    required this.suggestedAmount,
  });

  /// True when the receipt shows today's date — the only receipts accepted.
  bool get isFromToday => todayMatch != null;

  factory ReceiptScan.fromJson(Map<String, dynamic> json) => ReceiptScan(
        dates: ((json['dates'] as List?) ?? const []).map((e) => e as String).toList(),
        todayMatch: json['todayMatch'] as String?,
        amountCandidates: ((json['amountCandidates'] as List?) ?? const []).map((e) => e as num).toList(),
        suggestedAmount: json['suggestedAmount'] as num?,
      );
}

/// Client for the `/study-requests/*` endpoints — a center's request for a
/// study to be performed/uploaded, which an uploaded study later gets
/// linked to (either manually or via [match]/[UploadService._tryLink]'s
/// auto-match).
class StudyRequestsApi {
  final Dio _dio = DioClient.instance.dio;

  /// Study requests for the current center, optionally filtered by [status].
  Future<List<StudyRequest>> list({StudyRequestStatus? status}) async {
    final response = await _dio.get(
      '/study-requests',
      queryParameters: {if (status != null) 'status': status.toJson()},
    );
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => StudyRequest.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Fetches one study request by id.
  Future<StudyRequest> getById(String id) async {
    final response = await _dio.get('/study-requests/$id');
    return StudyRequest.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Has the backend OCR a payment receipt photo without storing it, so the
  /// form can pre-fill the amount and warn right away when the receipt is not
  /// dated today. [create] re-checks the date server-side.
  Future<ReceiptScan> scanReceipt(File receipt) async {
    final formData = FormData.fromMap({
      'receipt': await MultipartFile.fromFile(receipt.path),
    });
    final response = await _dio.post('/study-requests/receipt/scan', data: formData);
    return ReceiptScan.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Creates a study request. [accessionCode] is auto-generated client-side
  /// and prepended to [notes] since the backend has no dedicated
  /// accessionNumber column — see StudyRequest.accessionCode.
  Future<StudyRequest> create({
    required String patientName,
    String? patientId,
    int? patientAge,
    String? patientGender,
    PatientIdType patientIdType = PatientIdType.nationalId,
    String? guardianRelationship,
    required Modality modality,
    String? modalitySubtype,
    required String clinicalData,
    required String clinicalQuestion,
    required String accessionCode,
    String? notes,

    /// The amount on [receipt] (SDG). Required — the backend rejects a
    /// request without a receipt image dated today.
    required num price,
    required File receipt,
    File? requestImage,
    File? patientDoc,
  }) async {
    final combinedNotes =
        '$accessionCode${notes != null && notes.isNotEmpty ? ' $notes' : ''}';

    final formData = FormData.fromMap({
      'patientName': patientName,
      if (patientId != null) 'patientId': patientId,
      if (patientAge != null) 'patientAge': patientAge,
      if (patientGender != null) 'patientGender': patientGender,
      'patientIdType': patientIdType.toJson(),
      if (patientIdType == PatientIdType.guardianId && guardianRelationship != null)
        'guardianRelationship': guardianRelationship,
      'modality': modality.toJson(),
      if (modalitySubtype != null) 'modalitySubtype': modalitySubtype,
      'clinicalData': clinicalData,
      'clinicalQuestion': clinicalQuestion,
      'notes': combinedNotes,
      'price': price,
      'receipt': await MultipartFile.fromFile(receipt.path),
      if (requestImage != null)
        'requestImage': await MultipartFile.fromFile(requestImage.path),
      if (patientDoc != null)
        'patientDoc': await MultipartFile.fromFile(patientDoc.path),
    });

    final response = await _dio.post('/study-requests', data: formData);
    return StudyRequest.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Cancels a pending study request.
  Future<void> cancel(String id) async {
    await _dio.delete('/study-requests/$id');
  }

  /// Only allowed while the request is still PENDING — the backend rejects
  /// edits once a study has been uploaded/linked.
  Future<StudyRequest> update(
    String id, {
    String? clinicalData,
    String? clinicalQuestion,
    String? notes,
    num? price,
  }) async {
    final response = await _dio.patch(
      '/study-requests/$id',
      data: {
        if (clinicalData != null) 'clinicalData': clinicalData,
        if (clinicalQuestion != null) 'clinicalQuestion': clinicalQuestion,
        if (notes != null) 'notes': notes,
        if (price != null) 'price': price,
      },
    );
    return StudyRequest.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Redeems a code scanned from a patient's SudaCare QR (the
  /// `sudacare:patient-qr:<code>` payload minus the prefix — see
  /// QrScannerScreen) into the same field shape the create-request form's
  /// OCR flow already fills in. The code is single-use: a second call with
  /// the same code throws (404).
  Future<QrLookupResult> qrLookup(String code) async {
    final response = await _dio.post('/study-requests/qr-lookup', data: {'code': code});
    final data = response.data['data'] ?? response.data;
    return QrLookupResult.fromJson(data as Map<String, dynamic>);
  }

  /// GET /study-requests/match — matches on patientId (exact) and/or
  /// accessionNumber (substring search against the `notes` field).
  Future<StudyRequest?> match({
    String? accessionNumber,
    String? patientId,
  }) async {
    if (accessionNumber == null && patientId == null) return null;
    final response = await _dio.get(
      '/study-requests/match',
      queryParameters: {
        if (accessionNumber != null) 'accessionNumber': accessionNumber,
        if (patientId != null) 'patientId': patientId,
      },
    );
    final data = response.data['data'] ?? response.data;
    if (data == null) return null;
    return StudyRequest.fromJson(data as Map<String, dynamic>);
  }

  /// Links an uploaded study to a study request, marking it fulfilled.
  Future<StudyRequest> linkStudy(String requestId, String studyId) async {
    final response = await _dio.post(
      '/study-requests/$requestId/link-study',
      data: {'studyId': studyId},
    );
    return StudyRequest.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }
}
