import 'dart:math' as math;

import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';

/// In-app turn-by-turn for the driver (RF-C12): from the driver's position,
/// the next maneuver and what is left of the route.
class RouteGuide {
  RouteGuide(this.route) {
    final points = route.points;
    _along = [0];
    for (var i = 1; i < points.length; i++) {
      _along.add(_along.last + _meters(points[i - 1], points[i]));
    }
    _stepAlong = [for (final s in route.steps) _project(s.at).along];
  }

  final RouteResult route;
  late final List<double> _along;
  late final List<double> _stepAlong;

  double get totalMeters => _along.last;

  /// The next maneuver ahead of [position] and how far it is, or null
  /// once only the arrival is left behind.
  ({RouteStep step, double meters})? next(GeoPoint position) {
    final here = _project(position).along;
    for (var i = 0; i < route.steps.length; i++) {
      // A few meters of slack: GPS points sit beside the street.
      if (_stepAlong[i] > here + 8) {
        return (step: route.steps[i], meters: _stepAlong[i] - here);
      }
    }
    return null;
  }

  double metersLeft(GeoPoint position) =>
      math.max(0, totalMeters - _project(position).along);

  /// How far [position] is from the route line (RN-63 uses 500 m).
  double metersOffRoute(GeoPoint position) => _project(position).off;

  /// The part of the route still ahead of [position], starting where the
  /// driver is on it, so the line on the map shrinks as they ride.
  List<GeoPoint> ahead(GeoPoint position) {
    final points = route.points;
    if (points.length < 2) return points;
    final here = _project(position);
    final i = here.segment;
    final start = points[i - 1].lerpTo(points[i], here.t);
    return [start, ...points.sublist(i)];
  }

  /// Closest point of the route to [p]: meters along the route, meters
  /// away from it, and where it falls: [t] of the way along the segment
  /// that ends at point [segment]. Flat-earth math is exact enough inside
  /// a city.
  ({double along, double off, int segment, double t}) _project(GeoPoint p) {
    final points = route.points;
    if (points.length < 2) {
      return (along: 0, off: _meters(points.first, p), segment: 0, t: 0);
    }
    var best = (along: 0.0, off: double.infinity, segment: 1, t: 0.0);
    for (var i = 1; i < points.length; i++) {
      final a = _xy(points[i - 1], p);
      final b = _xy(points[i], p);
      final dx = b.x - a.x, dy = b.y - a.y;
      final len2 = dx * dx + dy * dy;
      final t = len2 == 0
          ? 0.0
          : ((-a.x * dx - a.y * dy) / len2).clamp(0.0, 1.0);
      final cx = a.x + t * dx, cy = a.y + t * dy;
      final off = math.sqrt(cx * cx + cy * cy);
      if (off < best.off) {
        best = (
          along: _along[i - 1] + t * math.sqrt(len2),
          off: off,
          segment: i,
          t: t,
        );
      }
    }
    return best;
  }

  /// [q] in meters east and north of [origin].
  static ({double x, double y}) _xy(GeoPoint q, GeoPoint origin) => (
    x: (q.lng - origin.lng) * 111320 * math.cos(origin.lat * math.pi / 180),
    y: (q.lat - origin.lat) * 110574,
  );

  static double _meters(GeoPoint a, GeoPoint b) => a.distanceKmTo(b) * 1000;
}

/// "120 m" or "1.4 km", the way navigation apps read distances.
String formatMeters(double meters) {
  if (meters < 1000) {
    final rounded = meters < 100
        ? (meters / 10).round() * 10
        : (meters / 50).round() * 50;
    return '${math.max(10, rounded)} m';
  }
  return '${(meters / 1000).toStringAsFixed(1)} km';
}
