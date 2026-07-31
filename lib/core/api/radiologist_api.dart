import 'package:dio/dio.dart';
import '../models/radiologist.dart';
import 'dio_client.dart';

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
  });

  String get fullName => '$firstName $lastName'.trim();

  factory ContractedRadiologist.fromJson(Map<String, dynamic> json) {
    final radiologist = json['radiologist'] as Map<String, dynamic>? ?? {};
    final user = radiologist['user'] as Map<String, dynamic>?;
    return ContractedRadiologist(
      contractId: json['id'] as String,
      radiologistId: json['radiologistId'] as String? ?? radiologist['id'] as String? ?? '',
      firstName: user?['firstName'] as String? ?? '',
      lastName: user?['lastName'] as String? ?? '',
      email: user?['email'] as String? ?? '',
      phone: radiologist['phone'] as String?,
      specialization: (radiologist['specialization'] as List?)?.cast<String>() ?? const [],
      rating: (radiologist['rating'] as num?)?.toDouble() ?? 0,
      totalReviews: radiologist['totalReviews'] as int? ?? 0,
      startDate: DateTime.parse(json['startDate'] as String),
      endDate: DateTime.parse(json['endDate'] as String),
      isActive: json['isActive'] as bool? ?? true,
    );
  }
}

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

class RadiologistApi {
  final Dio _dio = DioClient.instance.dio;

  Future<RadiologistProfile> myProfile() async {
    final response = await _dio.get('/radiologists/my-profile');
    return RadiologistProfile.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  Future<RadiologistProfile> updateMyProfile(Map<String, dynamic> fields) async {
    final response = await _dio.patch('/radiologists/my-profile', data: fields);
    return RadiologistProfile.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  Future<void> uploadCertificate(String filePath) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
    });
    await _dio.post('/radiologists/upload-certificate', data: formData);
  }

  Future<int> slots() async {
    final response = await _dio.get('/radiologists/slots');
    final data = response.data['data'] ?? response.data;
    if (data is Map) return (data['available'] as num?)?.toInt() ?? 0;
    return (data as num?)?.toInt() ?? 0;
  }

  Future<Map<String, dynamic>> performance() async {
    final response = await _dio.get('/radiologists/performance');
    return (response.data['data'] ?? response.data) as Map<String, dynamic>;
  }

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
    final response = await _dio.get('/radiologists/search', queryParameters: {
      if (specialization != null) 'specialization': specialization,
      if (minRating != null) 'minRating': minRating,
      if (isVerified != null) 'isVerified': isVerified,
      if (workPreference != null) 'workPreference': workPreference,
    });
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => RadiologistSearchResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
