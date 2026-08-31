import 'package:dio/dio.dart';
import 'dio_client.dart';

/// Client for the generic `/users/me` self-service endpoints — basic
/// profile fields and avatar, available to every role (role-specific data
/// like a radiologist's bio/certificate goes through their own API client).
class UsersApi {
  final Dio _dio = DioClient.instance.dio;

  /// Updates the caller's own firstName/lastName/phone/position. Only
  /// non-null fields are sent, so a partial update doesn't clobber the rest.
  Future<Map<String, dynamic>> updateMe({
    String? firstName,
    String? lastName,
    String? phone,
    String? position,
  }) async {
    final response = await _dio.patch('/users/me', data: {
      if (firstName != null) 'firstName': firstName,
      if (lastName != null) 'lastName': lastName,
      if (phone != null) 'phone': phone,
      if (position != null) 'position': position,
    });
    return (response.data['data'] ?? response.data) as Map<String, dynamic>;
  }

  /// Uploads a new profile photo (JPG/PNG/WEBP, max 5MB), overwriting
  /// whatever was there before. Returns the new avatarUrl.
  Future<String> uploadAvatar(String filePath) async {
    final formData = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(filePath),
    });
    final response = await _dio.post('/users/me/avatar', data: formData);
    final data = (response.data['data'] ?? response.data) as Map<String, dynamic>;
    return data['avatarUrl'] as String;
  }
}
