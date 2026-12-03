import 'dart:convert';

import 'package:http/http.dart' as http;

/// Mapbox Geocoding v6 client.
///
/// Selected coordinates and addresses are stored with ride quotes, so this
/// client requests permanent geocoding. Do not enable this in production until
/// Mapbox has explicitly approved Permanent Geocoding access for this account
/// and confirmed the intended ride-hailing use and storage rights.
class MapboxGeocodingService {
  MapboxGeocodingService({
    required this.accessToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String accessToken;
  final http.Client _client;

  Future<List<MapboxPlace>> search(
    String query, {
    double? proximityLatitude,
    double? proximityLongitude,
    String countryCode = 'GE',
    int limit = 6,
  }) async {
    _ensureConfigured();
    final normalizedQuery = query.trim();
    if (normalizedQuery.length < 3) return const [];

    final params = <String, String>{
      'q': normalizedQuery,
      'access_token': accessToken,
      'country': countryCode,
      'limit': limit.clamp(1, 10).toString(),
      'autocomplete': 'false',
      'permanent': 'true',
    };
    if (proximityLatitude != null && proximityLongitude != null) {
      params['proximity'] = '$proximityLongitude,$proximityLatitude';
    }

    final uri = Uri.https(
      'api.mapbox.com',
      '/search/geocode/v6/forward',
      params,
    );
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw MapboxGeocodingException(
        'Mapbox მისამართის ძებნა ვერ შესრულდა (${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const MapboxGeocodingException(
        'Mapbox-მა არასწორი პასუხი დააბრუნა.',
      );
    }
    final features = decoded['features'];
    if (features is! List) return const [];

    return features
        .whereType<Map>()
        .map((feature) => MapboxPlace.fromFeature(
              Map<String, dynamic>.from(feature),
            ))
        .whereType<MapboxPlace>()
        .take(limit)
        .toList(growable: false);
  }

  Future<MapboxPlace?> reverseGeocode({
    required double latitude,
    required double longitude,
    String countryCode = 'GE',
  }) async {
    _ensureConfigured();
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw const MapboxGeocodingException(
        'რუკაზე არჩეული კოორდინატები არასწორია.',
      );
    }

    final uri = Uri.https(
      'api.mapbox.com',
      '/search/geocode/v6/reverse',
      {
        'longitude': longitude.toString(),
        'latitude': latitude.toString(),
        'country': countryCode,
        'limit': '1',
        'permanent': 'true',
        'access_token': accessToken,
      },
    );
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw MapboxGeocodingException(
        'Mapbox-მა არჩეული წერტილის მისამართი ვერ დაადგინა (${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return null;
    final features = decoded['features'];
    if (features is! List || features.isEmpty || features.first is! Map) {
      return null;
    }
    return MapboxPlace.fromFeature(
      Map<String, dynamic>.from(features.first as Map),
    );
  }

  void _ensureConfigured() {
    if (accessToken.trim().isEmpty) {
      throw const MapboxGeocodingException(
        'Mapbox Public Token ჯერ არ არის დაყენებული.',
      );
    }
  }

  void close() => _client.close();
}

class MapboxPlace {
  const MapboxPlace({
    required this.title,
    required this.address,
    required this.latitude,
    required this.longitude,
  });

  final String title;
  final String address;
  final double latitude;
  final double longitude;

  static MapboxPlace? fromFeature(Map<String, dynamic> feature) {
    final geometry = feature['geometry'];
    final properties = feature['properties'];
    if (geometry is! Map || properties is! Map) return null;

    final coordinates = geometry['coordinates'];
    if (coordinates is! List || coordinates.length < 2) return null;
    final longitude = coordinates[0];
    final latitude = coordinates[1];
    if (longitude is! num || latitude is! num) return null;

    final props = Map<String, dynamic>.from(properties);
    final name = (props['name_preferred'] ??
            props['name'] ??
            props['full_address'] ??
            '')
        .toString()
        .trim();
    final fullAddress = (props['full_address'] ??
            props['place_formatted'] ??
            name)
        .toString()
        .trim();
    if (name.isEmpty && fullAddress.isEmpty) return null;

    return MapboxPlace(
      title: name.isEmpty ? fullAddress : name,
      address: fullAddress.isEmpty ? name : fullAddress,
      latitude: latitude.toDouble(),
      longitude: longitude.toDouble(),
    );
  }
}

class MapboxGeocodingException implements Exception {
  const MapboxGeocodingException(this.message);

  final String message;

  @override
  String toString() => message;
}
