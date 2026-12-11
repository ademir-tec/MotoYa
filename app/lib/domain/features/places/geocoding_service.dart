import 'dart:async';

import 'package:motoya/domain/features/places/place.dart';

/// Turns a point on the map into an address the passenger recognizes

/// (RN-27). Photon runs on MotoYa's server later (section 8.1).

abstract interface class GeocodingService {
  Future<Place> reverse(GeoPoint point);
}

/// Title of a point with no address.

const unnamedPointTitle = 'Punto elegido en el mapa';

/// When no address comes back: names the point after the closest known

/// place so the passenger still knows where it is.

Place placeNear(GeoPoint point) {
  final closest = huamangaPlaces.reduce(
    (a, b) =>
        a.point.distanceKmTo(point) <= b.point.distanceKmTo(point) ? a : b,
  );

  final meters = (closest.point.distanceKmTo(point) * 1000).round();

  return Place(
    'map:${point.lat.toStringAsFixed(6)},${point.lng.toStringAsFixed(6)}',

    unnamedPointTitle,

    meters < 50
        ? closest.name
        : 'A unos ${(meters / 10).round() * 10} m de ${closest.name}',

    point,
  );
}
