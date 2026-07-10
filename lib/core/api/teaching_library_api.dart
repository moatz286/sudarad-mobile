import 'package:dio/dio.dart';
import 'dio_client.dart';

class LibraryPost {
  final String id;
  final String title;
  final String content;
  final String? imageUrl;
  final String? category;

  LibraryPost({
    required this.id,
    required this.title,
    required this.content,
    this.imageUrl,
    this.category,
  });

  factory LibraryPost.fromJson(Map<String, dynamic> json) => LibraryPost(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        content: json['content'] as String? ?? '',
        imageUrl: json['imageUrl'] as String?,
        category: json['category'] as String?,
      );
}

class TeachingFavorite {
  final String id;
  final String studyId;
  final String? notes;

  TeachingFavorite({required this.id, required this.studyId, this.notes});

  factory TeachingFavorite.fromJson(Map<String, dynamic> json) =>
      TeachingFavorite(
        id: json['id'] as String,
        studyId: json['studyId'] as String,
        notes: json['notes'] as String?,
      );
}

class TeachingLibraryApi {
  final Dio _dio = DioClient.instance.dio;

  Future<List<LibraryPost>> posts({String? category}) async {
    final response = await _dio.get('/teaching-library/posts', queryParameters: {
      if (category != null) 'category': category,
    });
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => LibraryPost.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<LibraryPost>> popular({int limit = 10}) async {
    final response = await _dio
        .get('/teaching-library/popular', queryParameters: {'limit': limit});
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => LibraryPost.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<LibraryPost>> byModality(String modality) async {
    final response = await _dio.get('/teaching-library/modality/$modality');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => LibraryPost.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<TeachingFavorite>> myFavorites() async {
    final response = await _dio.get('/teaching-library/favorites');
    final data = (response.data['data'] ?? response.data) as List;
    return data
        .map((e) => TeachingFavorite.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> addFavorite(String studyId, {String? notes}) async {
    await _dio.post('/teaching-library/favorites', data: {
      'studyId': studyId,
      if (notes != null) 'notes': notes,
    });
  }

  Future<void> updateFavoriteNotes(String id, String notes) async {
    await _dio.patch('/teaching-library/favorites/$id', data: {'notes': notes});
  }

  Future<void> removeFavorite(String id) async {
    await _dio.delete('/teaching-library/favorites/$id');
  }
}
