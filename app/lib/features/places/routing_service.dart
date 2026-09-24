import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'place.dart';

class RouteResult {
  const RouteResult({
    required this.points,
    required this.distanceKm,
    required this.minutes,
  });

  final List<GeoPoint> points;
  final double distanceKm;
  final int minutes;
}

/// Computes the route between two points (RN-24).
abstract interface class RoutingService {
  Future<RouteResult> route(GeoPoint from, GeoPoint to);
}

/// Average motorcycle speed in Huamanga traffic. Street routers assume car
/// speeds, so every implementation derives the time from the distance.
const averageMotoKmh = 18.0;

int minutesForKm(double km) => (km / averageMotoKmh * 60).ceil() + 1;

/// Straight line with a detour factor. Only a fallback when no router
/// answers; the line on the map crosses blocks.
class EstimatedRoutingService implements RoutingService {
  /// Streets are longer than a straight line; 1.35 is a common city factor.
  static const detourFactor = 1.35;

  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) async {
    final km = from.distanceKmTo(to) * detourFactor;
    return RouteResult(
      points: [from, to],
      distanceKm: _roundKm(km),
      minutes: minutesForKm(km),
    );
  }
}

/// MotoYa's own GraphHopper server with the motorbike profile, which
/// respects one-way streets (section 8.1). Asks for alternatives and keeps
/// the shortest, because the fare is charged per km (RN-24).
class GraphHopperRoutingService implements RoutingService {
  GraphHopperRoutingService(this.baseUrl, this.client, {this.profile = 'moto'});

  final String baseUrl;
  final String profile;
  final http.Client client;

  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) async {
    final uri = Uri.parse('$baseUrl/route').replace(
      queryParameters: {
        'point': ['${from.lat},${from.lng}', '${to.lat},${to.lng}'],
        'profile': profile,
        'points_encoded': 'false',
        'algorithm': 'alternative_route',
        'alternative_route.max_paths': '3',
        'instructions': 'false',
      },
    );
    final body = await _getJson(client, uri);
    final paths = (body['paths'] as List).cast<Map<String, dynamic>>();
    return _shortest([
      for (final p in paths)
        (
          meters: (p['distance'] as num).toDouble(),
          coordinates: (p['points'] as Map<String, dynamic>)['coordinates'],
        ),
    ]);
  }
}

/// The public OSRM demo server, for development only: its terms allow light
/// use and it has no motorbike profile. Replaced by
/// [GraphHopperRoutingService] once `GRAPHHOPPER_URL` is set.
class OsrmRoutingService implements RoutingService {
  OsrmRoutingService(this.client);

  final http.Client client;

  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) async {
    final uri = Uri.https(
      'router.project-osrm.org',
      '/route/v1/driving/${from.lng},${from.lat};${to.lng},${to.lat}',
      {'overview': 'full', 'geometries': 'geojson', 'alternatives': 'true'},
    );
    final body = await _getJson(client, uri);
    if (body['code'] != 'Ok') throw StateError('OSRM: ${body['code']}');
    final routes = (body['routes'] as List).cast<Map<String, dynamic>>();
    return _shortest([
      for (final r in routes)
        (
          meters: (r['distance'] as num).toDouble(),
          coordinates: (r['geometry'] as Map<String, dynamic>)['coordinates'],
        ),
    ]);
  }
}

/// Tries [primary]; if it fails or takes too long, answers with [fallback]
/// so the passenger can still ask for a ride.
class FallbackRoutingService implements RoutingService {
  FallbackRoutingService(this.primary, this.fallback);

  final RoutingService primary;
  final RoutingService fallback;

  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) async {
    try {
      return await primary.route(from, to).timeout(const Duration(seconds: 8));
    } on Object {
      return fallback.route(from, to);
    }
  }
}

Future<Map<String, dynamic>> _getJson(http.Client client, Uri uri) async {
  final response = await client.get(uri);
  if (response.statusCode != 200) {
    throw http.ClientException('HTTP ${response.statusCode}', uri);
  }
  return jsonDecode(response.body) as Map<String, dynamic>;
}

/// Picks the shortest of the router's paths. Coordinates come as GeoJSON
/// `[lng, lat]` pairs.
RouteResult _shortest(List<({double meters, Object? coordinates})> paths) {
  if (paths.isEmpty) throw StateError('No route');
  final best = paths.reduce((a, b) => a.meters <= b.meters ? a : b);
  final points = [
    for (final c in (best.coordinates as List).cast<List>())
      GeoPoint((c[1] as num).toDouble(), (c[0] as num).toDouble()),
  ];
  if (points.length < 2) throw StateError('Empty route');
  final km = best.meters / 1000;
  return RouteResult(
    points: points,
    distanceKm: _roundKm(km),
    minutes: minutesForKm(km),
  );
}

double _roundKm(double km) => (km * 100).round() / 100;

/// `flutter run --dart-define=GRAPHHOPPER_URL=https://rutas.motoya.pe`
/// switches to MotoYa's own server.
const _graphHopperUrl = String.fromEnvironment('GRAPHHOPPER_URL');

final routingServiceProvider = Provider<RoutingService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final primary = _graphHopperUrl.isEmpty
      ? OsrmRoutingService(client)
      : GraphHopperRoutingService(_graphHopperUrl, client);
  return FallbackRoutingService(primary, EstimatedRoutingService());
});
