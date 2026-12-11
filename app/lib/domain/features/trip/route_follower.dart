import 'package:motoya/domain/features/places/place.dart';

/// Moves the driver's marker along the street route between GPS updates.
/// The position arrives every few seconds; drawn as it comes, the
/// motorbike would jump and cut through blocks at every corner. On the
/// route, it slides along the street instead.
class RouteFollower {
  RouteFollower({this.steps = 12, this.maxOffKm = 0.06});

  /// Points shown between two updates.
  final int steps;

  /// Farther than this from the route (the driver took another street),
  /// the marker goes straight to the real position.
  final double maxOffKm;

  List<GeoPoint> _route = const [];
  double? _shownKm;

  List<GeoPoint> get route => _route;

  /// A new route, for a new leg of the trip.
  void follow(List<GeoPoint> route) {
    _route = route;
    _shownKm = null;
  }

  /// The points to show, in order, to go from where the marker is to the
  /// driver's new [position].
  List<GeoPoint> stepsTo(GeoPoint position) {
    if (_route.length < 2) return [position];
    final on = projectOnPath(_route, position);
    if (on.offKm > maxOffKm) {
      _shownKm = null;
      return [position];
    }
    final from = _shownKm ?? on.alongKm;
    _shownKm = on.alongKm;
    // GPS noise backwards, or the first point: no animation.
    if (on.alongKm <= from) return [pointAtKm(_route, on.alongKm)];
    return [
      for (var i = 1; i <= steps; i++)
        pointAtKm(_route, from + (on.alongKm - from) * i / steps),
    ];
  }

  /// Kilometres of route still ahead of [position], or null off the route.
  double? kmLeft(GeoPoint position) {
    if (_route.length < 2) return null;
    final on = projectOnPath(_route, position);
    if (on.offKm > maxOffKm) return null;
    return pathLengthKm(_route) - on.alongKm;
  }
}
