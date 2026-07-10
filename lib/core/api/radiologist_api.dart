import 'package:dio/dio.dart';
import '../models/radiologist.dart';
import 'dio_client.dart';

class RadiologistSearchResult {
  final String id;
  final String firstName;
  final String lastName;
  final List<String> specialization;
  final double rating;
  final int totalReviews;
  final bool isVerified;

  RadiologistSearchResult({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.specialization,
    required this.rating,
    required this.totalReviews,
    required this.isVerified,
  });

  factory RadiologistSearchResult.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>?;
    return RadiologistSearchResult(
      id: json['id'] as String,
      firstName: user?['firstName'] as String? ?? '',
      lastName: user?['lastName'] as String? ?? '',
      specialization:
          (json['specialization'] as List?)?.cast<String>() ?? const [],
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
      totalReviews: json['totalReviews'] as int? ?? 0,
      isVerified: json['isVerified'] as bool? ?? false,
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

  /// GET /radiologists/search — used by CenterRadiologistsScreen. There is
  /// no invite/contract endpoint in the backend, so "invite new radiologist"
  /// is intentionally not implemented here.
  Future<List<RadiologistSearchResult>> search({
    List<String>? specialization,
    double? minRating,
  }) async {
    final response = await _dio.get('/radiologists/search', queryParameters: {
      if (specialization != null) 'specialization': specialization,
      if (minRating != null) 'minRating': minRating,
    });
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => RadiologistSearchResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
