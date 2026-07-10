import 'package:dio/dio.dart';
import 'dio_client.dart';

class MedicalCenter {
  final String id;
  final String name;
  final String? address;
  final String? phone;
  final bool isVerified;

  MedicalCenter({
    required this.id,
    required this.name,
    this.address,
    this.phone,
    required this.isVerified,
  });

  factory MedicalCenter.fromJson(Map<String, dynamic> json) => MedicalCenter(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        address: json['address'] as String?,
        phone: json['phone'] as String?,
        isVerified: json['isVerified'] as bool? ?? false,
      );
}

class CentersApi {
  final Dio _dio = DioClient.instance.dio;

  Future<MedicalCenter> myCenter() async {
    final response = await _dio.get('/centers/my-center');
    return MedicalCenter.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }
}
