import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/map_config.dart';
import 'google_services.dart';
import 'place.dart';

enum Maneuver {
  depart,
  straight,
  slightLeft,
  left,
  sharpLeft,
  slightRight,
  right,
  sharpRight,
  uTurn,
  roundabout,
  arrive,
}

/// One instruction of in-app navigation for the driver (RF-C12).
class RouteStep {
  const RouteStep({
    required this.maneuver,
    required this.text,
    required this.at,
    required this.meters,
  });

  final Maneuver maneuver;

  /// "Gira a la derecha en Jirón Cusco".
  final String text;

  /// Where the maneuver happens.
  final GeoPoint at;

  /// Length of the stretch that follows, up to the next maneuver.
  final double meters;
}

class RouteResult {
  const RouteResult({
    required this.points,
    required this.distanceKm,
    required this.minutes,
    this.steps = const [],
  });

  final List<GeoPoint> points;
  final double distanceKm;
  final int minutes;

  /// Turn-by-turn instructions; empty when the router gave none.
  final List<RouteStep> steps;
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
        'instructions': 'true',
        'locale': 'es',
      },
    );
    final body = await _getJson(client, uri);
    final paths = (body['paths'] as List).cast<Map<String, dynamic>>();
    return _shortest([
      for (final p in paths)
        (
          meters: (p['distance'] as num).toDouble(),
          coordinates: (p['points'] as Map<String, dynamic>)['coordinates'],
          steps: (List<GeoPoint> points) => _graphHopperSteps(p, points),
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
      {
        'overview': 'full',
        'geometries': 'geojson',
        'alternatives': 'true',
        'steps': 'true',
      },
    );
    final body = await _getJson(client, uri);
    if (body['code'] != 'Ok') throw StateError('OSRM: ${body['code']}');
    final routes = (body['routes'] as List).cast<Map<String, dynamic>>();
    return _shortest([
      for (final r in routes)
        (
          meters: (r['distance'] as num).toDouble(),
          coordinates: (r['geometry'] as Map<String, dynamic>)['coordinates'],
          steps: (List<GeoPoint> _) => _osrmSteps(r),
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

typedef _Path = ({
  double meters,
  Object? coordinates,
  List<RouteStep> Function(List<GeoPoint> points) steps,
});

List<RouteStep> _graphHopperSteps(
  Map<String, dynamic> path,
  List<GeoPoint> points,
) {
  final instructions = (path['instructions'] as List? ?? const [])
      .cast<Map<String, dynamic>>();
  return [
    for (final (index, i) in instructions.indexed)
      RouteStep(
        maneuver: index == 0
            ? Maneuver.depart
            : _graphHopperSign((i['sign'] as num).toInt()),
        text: i['text'] as String,
        at: points[((i['interval'] as List).first as num).toInt()],
        meters: (i['distance'] as num).toDouble(),
      ),
  ];
}

/// GraphHopper instruction signs, from its API documentation.
Maneuver _graphHopperSign(int sign) => switch (sign) {
  -3 => Maneuver.sharpLeft,
  -2 => Maneuver.left,
  -1 || -7 => Maneuver.slightLeft,
  1 || 7 => Maneuver.slightRight,
  2 => Maneuver.right,
  3 => Maneuver.sharpRight,
  4 || 5 => Maneuver.arrive,
  6 || -6 => Maneuver.roundabout,
  -98 || -8 || 8 => Maneuver.uTurn,
  _ => Maneuver.straight,
};

List<RouteStep> _osrmSteps(Map<String, dynamic> route) => [
  for (final leg in (route['legs'] as List? ?? const []))
    for (final step
        in ((leg as Map<String, dynamic>)['steps'] as List? ?? const [])
            .cast<Map<String, dynamic>>())
      _osrmStep(step),
];

RouteStep _osrmStep(Map<String, dynamic> s) {
  final m = s['maneuver'] as Map<String, dynamic>;
  final location = (m['location'] as List).cast<num>();
  final type = m['type'] as String;
  final modifier = m['modifier'] as String?;
  final name = (s['name'] as String?)?.trim() ?? '';
  final maneuver = switch ((type, modifier)) {
    ('depart', _) => Maneuver.depart,
    ('arrive', _) => Maneuver.arrive,
    ('roundabout' || 'rotary' || 'roundabout turn', _) => Maneuver.roundabout,
    (_, 'uturn') => Maneuver.uTurn,
    (_, 'sharp left') => Maneuver.sharpLeft,
    (_, 'left') => Maneuver.left,
    (_, 'slight left') => Maneuver.slightLeft,
    (_, 'sharp right') => Maneuver.sharpRight,
    (_, 'right') => Maneuver.right,
    (_, 'slight right') => Maneuver.slightRight,
    _ => Maneuver.straight,
  };
  return RouteStep(
    maneuver: maneuver,
    text: osrmInstruction(maneuver, name, exit: (m['exit'] as num?)?.toInt()),
    at: GeoPoint(location[1].toDouble(), location[0].toDouble()),
    meters: (s['distance'] as num).toDouble(),
  );
}

/// Spanish text for an OSRM maneuver; OSRM only gives its type.
String osrmInstruction(Maneuver maneuver, String street, {int? exit}) {
  final on = street.isEmpty ? '' : ' en $street';
  final by = street.isEmpty ? '' : ' por $street';
  return switch (maneuver) {
    Maneuver.depart => 'Sal$by',
    Maneuver.arrive => 'Llegaste al punto',
    Maneuver.straight => 'Sigue recto$by',
    Maneuver.slightLeft => 'Mantente a la izquierda$by',
    Maneuver.left => 'Gira a la izquierda$on',
    Maneuver.sharpLeft => 'Gira bien a la izquierda$on',
    Maneuver.slightRight => 'Mantente a la derecha$by',
    Maneuver.right => 'Gira a la derecha$on',
    Maneuver.sharpRight => 'Gira bien a la derecha$on',
    Maneuver.uTurn => 'Da la vuelta en U$on',
    Maneuver.roundabout =>
      exit == null
          ? 'Entra a la rotonda'
          : 'En la rotonda, toma la salida $exit$by',
  };
}

/// Picks the shortest of the router's paths. Coordinates come as GeoJSON
/// `[lng, lat]` pairs.
RouteResult _shortest(List<_Path> paths) {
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
    steps: best.steps(points),
  );
}

double _roundKm(double km) => (km * 100).round() / 100;

/// `flutter run --dart-define=GRAPHHOPPER_URL=https://rutas.motoya.pe`
/// switches to MotoYa's own server.
const _graphHopperUrl = String.fromEnvironment('GRAPHHOPPER_URL');

/// Google when a key is configured; if it fails, MotoYa's GraphHopper (or
/// the OSRM demo while developing), so routes still follow the streets;
/// the straight-line estimate only when every router fails.
final routingServiceProvider = Provider<RoutingService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final RoutingService free = _graphHopperUrl.isEmpty
      ? OsrmRoutingService(client)
      : GraphHopperRoutingService(_graphHopperUrl, client);
  final streets = FallbackRoutingService(free, EstimatedRoutingService());
  if (!useGoogleMaps) return streets;
  return FallbackRoutingService(
    GoogleRoutesService(
      client,
      apiKey: googleMapsApiKey,
      twoWheeler: googleTwoWheelerRoutes,
      androidPackage: googleAndroidCertSha1.isEmpty ? null : androidPackage,
      androidCertSha1: googleAndroidCertSha1.isEmpty
          ? null
          : googleAndroidCertSha1,
    ),
    streets,
  );
});
