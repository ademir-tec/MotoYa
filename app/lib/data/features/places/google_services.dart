import 'package:motoya/data/features/places/routing_service.dart';
import 'package:motoya/domain/features/places/geocoding_service.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;

/// Google Maps Platform Routes API (computeRoutes). Asks for alternatives
/// and keeps the shortest, because the fare is per km (RN-24). Returns the
/// steps with Google's Spanish instructions for the driver (RF-C12).
class GoogleRoutesService implements RoutingService {
  GoogleRoutesService(
    this.client, {
    required this.apiKey,
    this.twoWheeler = false,
    this.androidPackage,
    this.androidCertSha1,
  });

  final http.Client client;
  final String apiKey;

  /// Motorcycle routes; billed as Enterprise, so off by default.
  final bool twoWheeler;

  /// Only needed when the key is restricted to the Android app.
  final String? androidPackage;
  final String? androidCertSha1;

  static final _endpoint = Uri.https(
    'routes.googleapis.com',
    '/directions/v2:computeRoutes',
  );

  /// Only these fields are returned and billed.
  static const _fieldMask =
      'routes.distanceMeters,routes.polyline.encodedPolyline,'
      'routes.legs.steps.distanceMeters,routes.legs.steps.startLocation,'
      'routes.legs.steps.navigationInstruction';

  Map<String, dynamic> _point(GeoPoint p) => {
    'location': {
      'latLng': {'latitude': p.lat, 'longitude': p.lng},
    },
  };

  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) async {
    final response = await client.post(
      _endpoint,
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': apiKey,
        'X-Goog-FieldMask': _fieldMask,
        'X-Android-Package': ?androidPackage,
        'X-Android-Cert': ?androidCertSha1,
      },
      body: jsonEncode({
        'origin': _point(from),
        'destination': _point(to),
        'travelMode': twoWheeler ? 'TWO_WHEELER' : 'DRIVE',
        // Traffic-aware routing is billed higher and the fare does not
        // depend on traffic (RN-10).
        'routingPreference': 'TRAFFIC_UNAWARE',
        'computeAlternativeRoutes': true,
        'languageCode': 'es-419',
        'units': 'METRIC',
      }),
    );
    if (response.statusCode != 200) {
      throw http.ClientException(
        'Routes API ${response.statusCode}: ${response.body}',
        _endpoint,
      );
    }
    return googleRouteFromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }
}

/// Google Maps Platform Geocoding API, reverse (RN-27).
class GoogleGeocodingService implements GeocodingService {
  GoogleGeocodingService(
    this.client, {
    required this.apiKey,
    this.androidPackage,
    this.androidCertSha1,
  });

  final http.Client client;
  final String apiKey;

  /// Only needed when the key is restricted to the Android app.
  final String? androidPackage;
  final String? androidCertSha1;

  @override
  Future<Place> reverse(GeoPoint point) async {
    final uri = Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
      'latlng': '${point.lat},${point.lng}',
      'language': 'es',
      'key': apiKey,
    });
    final response = await client.get(
      uri,
      headers: {
        'X-Android-Package': ?androidPackage,
        'X-Android-Cert': ?androidCertSha1,
      },
    );
    if (response.statusCode != 200) {
      throw http.ClientException('Geocoding ${response.statusCode}', uri);
    }
    return googlePlaceFromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      point,
    );
  }
}

/// The shortest route of a computeRoutes answer.
RouteResult googleRouteFromJson(Map<String, dynamic> body) {
  final routes = (body['routes'] as List? ?? const [])
      .cast<Map<String, dynamic>>();
  if (routes.isEmpty) throw StateError('No route');
  final best = routes.reduce(
    (a, b) =>
        (a['distanceMeters'] as num? ?? 0) <= (b['distanceMeters'] as num? ?? 0)
        ? a
        : b,
  );
  final points = decodePolyline(
    (best['polyline'] as Map<String, dynamic>)['encodedPolyline'] as String,
  );
  if (points.length < 2) throw StateError('Empty route');
  final steps = <RouteStep>[
    for (final leg in (best['legs'] as List? ?? const []))
      for (final s
          in ((leg as Map<String, dynamic>)['steps'] as List? ?? const [])
              .cast<Map<String, dynamic>>())
        _googleStep(s),
  ];
  // Google gives no step for the arrival; the driver's banner needs one.
  steps.add(
    RouteStep(
      maneuver: Maneuver.arrive,
      text: 'Llegaste al punto',
      at: points.last,
      meters: 0,
    ),
  );
  final km = (best['distanceMeters'] as num? ?? 0) / 1000;
  return RouteResult(
    points: points,
    distanceKm: (km * 100).round() / 100,
    minutes: minutesForKm(km),
    steps: steps,
  );
}

RouteStep _googleStep(Map<String, dynamic> s) {
  final nav = s['navigationInstruction'] as Map<String, dynamic>? ?? const {};
  final latLng =
      (s['startLocation'] as Map<String, dynamic>)['latLng']
          as Map<String, dynamic>;
  final maneuver = switch (nav['maneuver'] as String?) {
    'DEPART' => Maneuver.depart,
    'TURN_LEFT' => Maneuver.left,
    'TURN_SHARP_LEFT' => Maneuver.sharpLeft,
    'TURN_SLIGHT_LEFT' || 'FORK_LEFT' || 'RAMP_LEFT' => Maneuver.slightLeft,
    'TURN_RIGHT' => Maneuver.right,
    'TURN_SHARP_RIGHT' => Maneuver.sharpRight,
    'TURN_SLIGHT_RIGHT' || 'FORK_RIGHT' || 'RAMP_RIGHT' => Maneuver.slightRight,
    'UTURN_LEFT' || 'UTURN_RIGHT' => Maneuver.uTurn,
    'ROUNDABOUT_LEFT' || 'ROUNDABOUT_RIGHT' => Maneuver.roundabout,
    _ => Maneuver.straight,
  };
  return RouteStep(
    maneuver: maneuver,
    text:
        (nav['instructions'] as String?)?.replaceAll('\n', ' ') ??
        osrmInstruction(maneuver, ''),
    at: GeoPoint(
      (latLng['latitude'] as num).toDouble(),
      (latLng['longitude'] as num).toDouble(),
    ),
    meters: (s['distanceMeters'] as num? ?? 0).toDouble(),
  );
}

/// Google's encoded polyline format (precision 5).
List<GeoPoint> decodePolyline(String encoded) {
  final points = <GeoPoint>[];
  var index = 0, lat = 0, lng = 0;
  int next() {
    var result = 0, shift = 0, b = 0;
    do {
      b = encoded.codeUnitAt(index++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
  }

  while (index < encoded.length) {
    lat += next();
    lng += next();
    points.add(GeoPoint(lat / 1e5, lng / 1e5));
  }
  return points;
}

/// "Jirón Asamblea 250" in "Cercado". Plus-code results are skipped.
Place googlePlaceFromJson(Map<String, dynamic> body, GeoPoint point) {
  if (body['status'] != 'OK') throw StateError('Geocoding ${body['status']}');
  final results = (body['results'] as List).cast<Map<String, dynamic>>().where(
    (r) => !(r['types'] as List).contains('plus_code'),
  );
  if (results.isEmpty) throw StateError('No address');
  final components = (results.first['address_components'] as List)
      .cast<Map<String, dynamic>>();
  String? part(String type) {
    for (final c in components) {
      if ((c['types'] as List).contains(type)) return c['long_name'] as String;
    }
    return null;
  }

  final route = part('route');
  final number = part('street_number');
  final title = route == null
      ? (part('premise') ?? part('point_of_interest') ?? unnamedPointTitle)
      : [route, ?number].join(' ');
  final detail =
      part('neighborhood') ??
      part('sublocality_level_1') ??
      part('sublocality') ??
      part('locality') ??
      'Huamanga';
  return Place(
    'map:${point.lat.toStringAsFixed(6)},${point.lng.toStringAsFixed(6)}',
    title,
    detail,
    point,
  );
}
