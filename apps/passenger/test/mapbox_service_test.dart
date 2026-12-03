import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moonride_passenger/mapbox_service.dart';

void main() {
  group('MapboxGeocodingService', () {
    test('forward search parses Mapbox GeoJSON coordinates in lon/lat order', () async {
      late Uri requestedUri;
      final client = MockClient((request) async {
        requestedUri = request.url;
        return http.Response(
          jsonEncode({
            'features': [
              {
                'type': 'Feature',
                'geometry': {
                  'type': 'Point',
                  'coordinates': [41.6367, 41.6168],
                },
                'properties': {
                  'name': 'Batumi',
                  'name_preferred': 'Batumi',
                  'full_address': 'Batumi, Georgia',
                  'place_formatted': 'Georgia',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final service = MapboxGeocodingService(
        accessToken: 'pk.test-token',
        client: client,
      );

      final results = await service.search(
        'Batumi',
        proximityLatitude: 41.6168,
        proximityLongitude: 41.6367,
      );

      expect(results, hasLength(1));
      expect(results.single.title, 'Batumi');
      expect(results.single.address, 'Batumi, Georgia');
      expect(results.single.longitude, 41.6367);
      expect(results.single.latitude, 41.6168);
      expect(requestedUri.host, 'api.mapbox.com');
      expect(requestedUri.path, '/search/geocode/v6/forward');
      expect(requestedUri.queryParameters['country'], 'GE');
      expect(requestedUri.queryParameters['permanent'], 'true');
      expect(requestedUri.queryParameters['proximity'], '41.6367,41.6168');
    });

    test('reverse geocoding returns a formatted address', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/search/geocode/v6/reverse');
        expect(request.url.queryParameters['longitude'], '41.6367');
        expect(request.url.queryParameters['latitude'], '41.6168');
        return http.Response(
          jsonEncode({
            'features': [
              {
                'geometry': {
                  'type': 'Point',
                  'coordinates': [41.6367, 41.6168],
                },
                'properties': {
                  'name': 'Europe Square',
                  'full_address': 'Europe Square, Batumi, Georgia',
                },
              },
            ],
          }),
          200,
        );
      });
      final service = MapboxGeocodingService(
        accessToken: 'pk.test-token',
        client: client,
      );

      final result = await service.reverseGeocode(
        latitude: 41.6168,
        longitude: 41.6367,
      );

      expect(result?.title, 'Europe Square');
      expect(result?.address, 'Europe Square, Batumi, Georgia');
    });

    test('empty token is rejected before making a request', () async {
      final service = MapboxGeocodingService(accessToken: '');

      expect(
        () => service.search('Batumi'),
        throwsA(isA<MapboxGeocodingException>()),
      );
    });
  });
}
