import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motoya/features/places/google_services.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/places/routing_service.dart';

void main() {
  test('decodes Google polylines (documentation example)', () {
    final points = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(points, hasLength(3));
    expect(points.first.lat, closeTo(38.5, 1e-6));
    expect(points.first.lng, closeTo(-120.2, 1e-6));
    expect(points.last.lat, closeTo(43.252, 1e-6));
    expect(points.last.lng, closeTo(-126.453, 1e-6));
  });

  test('Routes API: shortest route, Spanish steps and an arrival', () async {
    late Map<String, dynamic> sent;
    late Map<String, String> headers;
    final client = MockClient((request) async {
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      headers = request.headers;
      return http.Response(
        jsonEncode({
          'routes': [
            {
              'distanceMeters': 2600,
              'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC'},
              'legs': [],
            },
            {
              'distanceMeters': 2480,
              'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
              'legs': [
                {
                  'steps': [
                    {
                      'distanceMeters': 120,
                      'startLocation': {
                        'latLng': {'latitude': -13.16, 'longitude': -74.22},
                      },
                      'navigationInstruction': {
                        'maneuver': 'DEPART',
                        'instructions': 'Dirígete al norte por Jr. Asamblea',
                      },
                    },
                    {
                      'distanceMeters': 300,
                      'startLocation': {
                        'latLng': {'latitude': -13.159, 'longitude': -74.22},
                      },
                      'navigationInstruction': {
                        'maneuver': 'TURN_RIGHT',
                        'instructions': 'Gira a la derecha hacia Jr. Cusco',
                      },
                    },
                  ],
                },
              ],
            },
          ],
        }),
        200,
        // Google answers in UTF-8; the instructions carry accents.
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final route = await GoogleRoutesService(
      client,
      apiKey: 'test-key',
    ).route(const GeoPoint(-13.16, -74.22), const GeoPoint(-13.15, -74.21));

    expect(headers['x-goog-api-key'], 'test-key');
    expect(headers['x-goog-fieldmask'], contains('encodedPolyline'));
    expect(sent['travelMode'], 'DRIVE');
    expect(sent['computeAlternativeRoutes'], isTrue);
    expect(sent['languageCode'], 'es-419');
    expect(route.distanceKm, 2.48);
    expect(route.points, hasLength(3));
    expect(route.steps.map((s) => s.maneuver), [
      Maneuver.depart,
      Maneuver.right,
      Maneuver.arrive,
    ]);
    expect(route.steps[1].text, 'Gira a la derecha hacia Jr. Cusco');
  });

  test('motorcycle routes only when asked (billed as Enterprise)', () async {
    late Map<String, dynamic> sent;
    final client = MockClient((request) async {
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response('{"routes": []}', 200);
    });
    await expectLater(
      GoogleRoutesService(
        client,
        apiKey: 'k',
        twoWheeler: true,
      ).route(const GeoPoint(0, 0), const GeoPoint(0, 1)),
      throwsStateError,
    );
    expect(sent['travelMode'], 'TWO_WHEELER');
  });

  test('Geocoding: street and number, skipping plus codes', () {
    final place = googlePlaceFromJson({
      'status': 'OK',
      'results': [
        {
          'types': ['plus_code'],
          'address_components': [],
        },
        {
          'types': ['street_address'],
          'address_components': [
            {
              'long_name': '250',
              'types': ['street_number'],
            },
            {
              'long_name': 'Jirón Asamblea',
              'types': ['route'],
            },
            {
              'long_name': 'Cercado',
              'types': ['neighborhood', 'political'],
            },
            {
              'long_name': 'Ayacucho',
              'types': ['locality', 'political'],
            },
          ],
        },
      ],
    }, const GeoPoint(-13.16, -74.22));
    expect(place.name, 'Jirón Asamblea 250');
    expect(place.detail, 'Cercado');
  });

  test('Geocoding errors fall back to the known places', () {
    expect(
      () => googlePlaceFromJson({
        'status': 'REQUEST_DENIED',
        'results': [],
      }, const GeoPoint(0, 0)),
      throwsStateError,
    );
  });

  test('if Google is blocked, routes still follow the streets', () async {
    final google = GoogleRoutesService(
      MockClient(
        (_) async =>
            http.Response('{"error": {"status": "PERMISSION_DENIED"}}', 403),
      ),
      apiKey: 'k',
    );
    final osrm = OsrmRoutingService(
      MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 900.0,
                'geometry': {
                  'coordinates': [
                    [-74.223, -13.158],
                    [-74.220, -13.156],
                    [-74.2145, -13.1535],
                  ],
                },
              },
            ],
          }),
          200,
        ),
      ),
    );
    final route =
        await FallbackRoutingService(
          google,
          FallbackRoutingService(osrm, EstimatedRoutingService()),
        ).route(
          const GeoPoint(-13.158, -74.223),
          const GeoPoint(-13.1535, -74.2145),
        );
    expect(route.points, hasLength(3), reason: 'OSRM, not a straight line');
    expect(route.distanceKm, 0.9);
  });
}
