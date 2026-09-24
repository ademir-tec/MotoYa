import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/places/routing_service.dart';

const _from = GeoPoint(-13.16055, -74.22567);
const _to = GeoPoint(-13.149, -74.215);

void main() {
  test('GraphHopper: keeps the shortest alternative (RN-24)', () async {
    late Uri asked;
    final client = MockClient((request) async {
      asked = request.url;
      return http.Response(
        jsonEncode({
          'paths': [
            {
              'distance': 2519.0,
              'points': {
                'coordinates': [
                  [-74.2256, -13.1605],
                  [-74.2200, -13.1550],
                  [-74.2150, -13.1490],
                ],
              },
            },
            {
              'distance': 2478.0,
              'points': {
                'coordinates': [
                  [-74.2256, -13.1605],
                  [-74.2150, -13.1490],
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final route = await GraphHopperRoutingService(
      'https://rutas.example',
      client,
    ).route(_from, _to);

    expect(asked.path, '/route');
    expect(asked.queryParametersAll['point'], [
      '-13.16055,-74.22567',
      '-13.149,-74.215',
    ]);
    expect(asked.queryParameters['profile'], 'moto');
    expect(route.distanceKm, 2.48);
    expect(route.points, hasLength(2));
    // GeoJSON order is [lng, lat].
    expect(route.points.first, const GeoPoint(-13.1605, -74.2256));
    expect(route.minutes, minutesForKm(2.478));
  });

  test('OSRM: parses the GeoJSON route', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {
              'distance': 1400.0,
              'geometry': {
                'coordinates': [
                  [-74.2256, -13.1605],
                  [-74.2210, -13.1570],
                  [-74.2150, -13.1490],
                ],
              },
            },
          ],
        }),
        200,
      ),
    );

    final route = await OsrmRoutingService(client).route(_from, _to);
    expect(route.distanceKm, 1.4);
    expect(route.points, hasLength(3));
  });

  test('falls back to the estimate when the router fails', () async {
    final client = MockClient((_) async => http.Response('down', 503));
    final route = await FallbackRoutingService(
      OsrmRoutingService(client),
      EstimatedRoutingService(),
    ).route(_from, _to);
    expect(route.points, [_from, _to]);
  });
}
