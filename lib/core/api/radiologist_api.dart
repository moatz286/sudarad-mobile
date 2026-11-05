import 'package:dio/dio.dart';

import '../models/radiologist.dart';
import 'dio_client.dart';

/// A radiologist matching a center's search for contract candidates (not
/// yet contracted — see [ContractedRadiologist] for that).
class RadiologistSearchResult {
  final String id;
  final String firstName;
  final String lastName;
  final String email;
  final String? phone;
  final List<String> specialization;
  final double rating;
  final int totalReviews;
  final int slots;
  final bool isVerified;
  final String? workPreference;

  RadiologistSearchResult({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    this.phone,
    required this.specialization,
    required this.rating,
    required this.totalReviews,
    required this.slots,
    required this.isVerified,
    this.workPreference,
  });

  String get fullName => '$firstName $lastName'.trim();

  factory RadiologistSearchResult.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>?;
    return RadiologistSearchResult(
      id: json['id'] as String,
      firstName: user?['firstName'] as String? ?? '',
      lastName: user?['lastName'] as String? ?? '',
      email: user?['email'] as String? ?? '',
      phone: json['phone'] as String?,
      specialization:
          (json['specialization'] as List?)?.cast<String>() ?? const [],
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
      totalReviews: json['totalReviews'] as int? ?? 0,
      slots: json['slots'] as int? ?? 0,
      isVerified: json['isVerified'] as bool? ?? false,
      workPreference: json['workPreference'] as String?,
    );
  }
}

/// A radiologist under contract with a center, with the contract's dates
/// and active state.
class ContractedRadiologist {
  final String contractId;
  final String radiologistId;
  final String firstName;
  final String lastName;
  final String email;
  final String? phone;
  final List<String> specialization;
  final double rating;
  final int totalReviews;
  final DateTime startDate;
  final DateTime endDate;
  final bool isActive;
  final String status;

  ContractedRadiologist({
    required this.contractId,
    required this.radiologistId,
    required this.firstName,
    required this.lastName,
    required this.email,
    this.phone,
    required this.specialization,
    required this.rating,
    required this.totalReviews,
    required this.startDate,
    required this.endDate,
    required this.isActive,
    this.status = 'ACTIVE',
  });

  String get fullName => '$firstName $lastName'.trim();

  bool get blocksNewContract =>
      status.toUpperCase() == 'PENDING' ||
      (isActive && endDate.isAfter(DateTime.now()));

  factory ContractedRadiologist.fromJson(Map<String, dynamic> json) {
    final radiologist = json['radiologist'] as Map<String, dynamic>? ?? {};
    final user = radiologist['user'] as Map<String, dynamic>?;
    return ContractedRadiologist(
      contractId: json['id'] as String,
      radiologistId:
          json['radiologistId'] as String? ??
          radiologist['id'] as String? ??
          '',
      firstName: user?['firstName'] as String? ?? '',
      lastName: user?['lastName'] as String? ?? '',
      email: user?['email'] as String? ?? '',
      phone: radiologist['phone'] as String?,
      specialization:
          (radiologist['specialization'] as List?)?.cast<String>() ?? const [],
      rating: (radiologist['rating'] as num?)?.toDouble() ?? 0,
      totalReviews: radiologist['totalReviews'] as int? ?? 0,
      startDate: DateTime.parse(json['startDate'] as String),
      endDate: DateTime.parse(json['endDate'] as String),
      isActive: json['isActive'] as bool? ?? true,
      status:
          json['status'] as String? ??
          ((json['isActive'] as bool? ?? true) ? 'ACTIVE' : 'INACTIVE'),
    );
  }
}

/// A pending contract offer for the signed-in radiologist.
class ContractInvitation {
  final String id;
  final DateTime startDate;
  final DateTime endDate;
  final String centerId;
  final String centerName;
  final String? centerAddress;
  final String? centerCity;

  ContractInvitation({
    required this.id,
    required this.startDate,
    required this.endDate,
    required this.centerId,
    required this.centerName,
    this.centerAddress,
    this.centerCity,
  });

  factory ContractInvitation.fromJson(Map<String, dynamic> json) {
    final center = json['center'] as Map<String, dynamic>? ?? const {};
    return ContractInvitation(
      id: json['id'] as String,
      startDate: DateTime.parse(json['startDate'] as String),
      endDate: DateTime.parse(json['endDate'] as String),
      centerId: center['id'] as String? ?? '',
      centerName: center['name'] as String? ?? '',
      centerAddress: center['address'] as String?,
      centerCity: center['city'] as String?,
    );
  }
}

/// One automated payout to a radiologist under the 23/14/9 revenue-split
/// scheme (backend-computed; this is a read-only display record).
class Payout {
  final String id;
  final num amount;
  final String status;
  final DateTime createdAt;

  Payout({
    required this.id,
    required this.amount,
    required this.status,
    required this.createdAt,
  });

  factory Payout.fromJson(Map<String, dynamic> json) => Payout(
    id: json['id'] as String,
    amount: json['amount'] as num? ?? 0,
    status: json['status'] as String? ?? 'PENDING',
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

/// Whether the current radiologist has accepted the confidentiality
/// undertaking (see docs/DATA_RETENTION_AND_PRIVACY.md section 3.2, backend
/// repo) required before viewing case images, and the terms version that
/// requirement is currently pinned to.
class ConfidentialityAckStatus {
  final bool accepted;
  final String currentVersion;

  ConfidentialityAckStatus({
    required this.accepted,
    required this.currentVersion,
  });

  factory ConfidentialityAckStatus.fromJson(Map<String, dynamic> json) =>
      ConfidentialityAckStatus(
        accepted: json['accepted'] as bool? ?? false,
        currentVersion: json['currentVersion'] as String? ?? '',
      );
}

/// Client for the `/radiologists/*` endpoints — profile, credentials,
/// capacity, performance stats, and earnings.
class RadiologistApi {
  final Dio _dio = DioClient.instance.dio;

  Future<List<ContractInvitation>> myContractInvitations() async {
    final response = await _dio.get('/centers/my-contract-invitations');
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => ContractInvitation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> respondToContractInvitation(
    String contractId, {
    required bool accept,
  }) async {
    await _dio.patch(
      '/centers/contracts/$contractId/${accept ? 'accept' : 'reject'}',
    );
  }

  /// Whether the caller has accepted the current confidentiality
  /// undertaking version — re-check after a version bump, since acceptance
  /// doesn't carry forward across versions.
  Future<ConfidentialityAckStatus> confidentialityAckStatus() async {
    final response = await _dio.get('/radiologists/confidentiality-ack/status');
    return ConfidentialityAckStatus.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Records acceptance of the current confidentiality undertaking version.
  /// Idempotent server-side — safe to call even if already accepted.
  Future<void> acceptConfidentialityAck() async {
    await _dio.post('/radiologists/confidentiality-ack');
  }

  /// The current user's radiologist profile.
  Future<RadiologistProfile> myProfile() async {
    final response = await _dio.get('/radiologists/my-profile');
    return RadiologistProfile.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Partially updates the current radiologist's profile fields.
  Future<RadiologistProfile> updateMyProfile(
    Map<String, dynamic> fields,
  ) async {
    final response = await _dio.patch('/radiologists/my-profile', data: fields);
    return RadiologistProfile.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  /// Uploads a professional certification/credential document for review.
  Future<void> uploadCertificate(String filePath) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
    });
    await _dio.post('/radiologists/upload-certificate', data: formData);
  }

  /// Uploads a signature image, replacing whatever renders on the
  /// attestation line of this radiologist's FINAL reports.
  Future<void> uploadSignature(String filePath) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
    });
    await _dio.post('/radiologists/upload-signature', data: formData);
  }

  /// Remaining study-review capacity (how many more studies this
  /// radiologist can currently take on).
  Future<int> slots() async {
    final response = await _dio.get('/radiologists/slots');
    final data = response.data['data'] ?? response.data;
    if (data is Map) return (data['available'] as num?)?.toInt() ?? 0;
    return (data as num?)?.toInt() ?? 0;
  }

  /// Aggregate performance metrics (e.g. turnaround time, volume, rating)
  /// shown on the radiologist's dashboard.
  Future<Map<String, dynamic>> performance() async {
    final response = await _dio.get('/radiologists/performance');
    return (response.data['data'] ?? response.data) as Map<String, dynamic>;
  }

  /// The current radiologist's payout history.
  Future<List<Payout>> myPayouts() async {
    final response = await _dio.get('/radiologists/my-payouts');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => Payout.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// GET /radiologists/search — used by CenterRadiologistsScreen's Available
  /// tab. Contracting a radiologist to a center goes through
  /// CentersApi.createContract, not this endpoint.
  Future<List<RadiologistSearchResult>> search({
    List<String>? specialization,
    double? minRating,
    bool? isVerified,
    String? workPreference,
  }) async {
    final response = await _dio.get(
      '/radiologists/search',
      queryParameters: {
        if (specialization != null) 'specialization': specialization,
        if (minRating != null) 'minRating': minRating,
        if (isVerified != null) 'isVerified': isVerified,
        if (workPreference != null) 'workPreference': workPreference,
      },
    );
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => RadiologistSearchResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
