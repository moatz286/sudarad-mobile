import 'dio_client.dart';

class PlaceSuggestion {
  final String placeId;
  final String mainText;
  final String secondaryText;
  const PlaceSuggestion(this.placeId, this.mainText, this.secondaryText);
}

class ResolvedPlace {
  final String address;
  final double latitude;
  final double longitude;
  final String? city;
  const ResolvedPlace(this.address, this.latitude, this.longitude, this.city);

  factory ResolvedPlace.fromJson(Map<String, dynamic> j) => ResolvedPlace(
        (j['address'] as String?) ?? '',
        (j['latitude'] as num).toDouble(),
        (j['longitude'] as num).toDouble(),
        j['city'] as String?,
      );
}

/// Address suggestions, place lookup and reverse geocoding. The backend proxies
/// Google Places so no Google key ships in the app for these calls.
class GeoApi {
  final _dio = DioClient.instance.dio;

  dynamic _body(dynamic data) =>
      (data is Map && data.containsKey('data')) ? data['data'] : data;

  Future<List<PlaceSuggestion>> autocomplete(
      String q, String sessionToken, String language) async {
    final r = await _dio.get('/geo/autocomplete', queryParameters: {
      'q': q,
      'sessionToken': sessionToken,
      'language': language,
    });
    return (_body(r.data) as List)
        .map((e) => PlaceSuggestion(e['placeId'] as String,
            (e['mainText'] ?? '') as String, (e['secondaryText'] ?? '') as String))
        .toList();
  }

  Future<ResolvedPlace> place(
      String placeId, String sessionToken, String language) async {
    final r = await _dio.get('/geo/place/${Uri.encodeComponent(placeId)}',
        queryParameters: {'sessionToken': sessionToken, 'language': language});
    return ResolvedPlace.fromJson(_body(r.data) as Map<String, dynamic>);
  }

  Future<ResolvedPlace> reverse(double lat, double lng, String language) async {
    final r = await _dio.get('/geo/reverse',
        queryParameters: {'lat': lat, 'lng': lng, 'language': language});
    return ResolvedPlace.fromJson(_body(r.data) as Map<String, dynamic>);
  }
}
