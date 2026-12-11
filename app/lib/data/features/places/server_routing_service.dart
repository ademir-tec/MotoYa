import 'package:cloud_functions/cloud_functions.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';

/// Live passenger quotation; no local fare or estimated route fallback.
class ServerRoutingService implements RoutingService {
  ServerRoutingService({FirebaseFunctions? functions})
    : _functions = functions ?? appFunctions;
  final FirebaseFunctions _functions;

  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) async {
    final result = await _functions.httpsCallable('createRideQuote').call({
      'pickup': {'lat': from.lat, 'lng': from.lng},
      'destination': {'lat': to.lat, 'lng': to.lng},
    });
    return serverRouteFrom(Map<String, dynamic>.from(result.data as Map));
  }
}

RouteResult serverRouteFrom(Map<String, dynamic> data) => RouteResult(
  points: decodePolyline6(data['geometry'] as String),
  distanceKm: (data['distanceKm'] as num).toDouble(),
  minutes: ((data['durationSeconds'] as num) / 60).ceil(),
  quote: ServerQuote(
    id: data['quoteId'] as String,
    recommended: (data['recommended'] as num).toDouble(),
    min: (data['min'] as num).toDouble(),
    max: (data['max'] as num).toDouble(),
    expiresAt: DateTime.fromMillisecondsSinceEpoch(
      (data['expiresAt'] as num).toInt(),
    ),
  ),
);

List<GeoPoint> decodePolyline6(String encoded) {
  var index = 0, lat = 0, lng = 0;
  int next() {
    var value = 0, shift = 0;
    while (index < encoded.length && shift <= 30) {
      final byte = encoded.codeUnitAt(index++) - 63;
      if (byte < 0 || byte > 63) throw const FormatException('Ruta inválida');
      value |= (byte & 31) << shift;
      if (byte < 32) return value.isOdd ? ~(value >> 1) : value >> 1;
      shift += 5;
    }
    throw const FormatException('Ruta incompleta');
  }

  final points = <GeoPoint>[];
  while (index < encoded.length) {
    lat += next();
    lng += next();
    points.add(GeoPoint(lat / 1e6, lng / 1e6));
  }
  if (points.length < 2) throw const FormatException('Ruta vacía');
  return points;
}
