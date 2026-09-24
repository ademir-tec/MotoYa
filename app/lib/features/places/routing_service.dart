import 'package:flutter_riverpod/flutter_riverpod.dart';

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
///
/// [EstimatedRoutingService] is a stand-in until the GraphHopper server is
/// running (section 8.1); swap the provider then.
abstract interface class RoutingService {
  Future<RouteResult> route(GeoPoint from, GeoPoint to);
}

class EstimatedRoutingService implements RoutingService {
  /// Streets are longer than a straight line; 1.35 is a common city factor.
  static const detourFactor = 1.35;

  /// Average motorcycle speed in Huamanga traffic.
  static const averageKmh = 18.0;

  @override
  Future<RouteResult> route(GeoPoint from, GeoPoint to) async {
    final km = from.distanceKmTo(to) * detourFactor;
    return RouteResult(
      points: [from, to],
      distanceKm: (km * 100).round() / 100,
      minutes: (km / averageKmh * 60).ceil() + 1,
    );
  }
}

final routingServiceProvider = Provider<RoutingService>(
  (ref) => EstimatedRoutingService(),
);
