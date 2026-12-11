import 'dart:async';

import 'package:motoya/domain/features/places/place.dart';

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
    this.quote,
  });

  final List<GeoPoint> points;
  final double distanceKm;
  final int minutes;

  /// Turn-by-turn instructions; empty when the router gave none.
  final List<RouteStep> steps;
  final ServerQuote? quote;
}

/// Prices and limits issued by the backend for one route.
class ServerQuote {
  const ServerQuote({
    required this.id,
    required this.recommended,
    required this.min,
    required this.max,
    required this.expiresAt,
  });
  final String id;
  final double recommended;
  final double min;
  final double max;
  final DateTime expiresAt;
}

/// Computes the route between two points (RN-24).
abstract interface class RoutingService {
  Future<RouteResult> route(GeoPoint from, GeoPoint to);
}

/// Average motorcycle speed in Huamanga traffic. Street routers assume car
/// speeds, so every implementation derives the time from the distance.
const averageMotoKmh = 18.0;

int minutesForKm(double km) => (km / averageMotoKmh * 60).ceil() + 1;
