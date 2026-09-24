import 'dart:math' as math;

class GeoPoint {
  const GeoPoint(this.lat, this.lng);

  final double lat;
  final double lng;

  /// Straight-line distance in kilometres (haversine).
  double distanceKmTo(GeoPoint other) {
    const earthRadiusKm = 6371.0;
    double rad(double deg) => deg * math.pi / 180;
    final dLat = rad(other.lat - lat);
    final dLng = rad(other.lng - lng);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat)) *
            math.cos(rad(other.lat)) *
            math.pow(math.sin(dLng / 2), 2);
    return earthRadiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}

class Place {
  const Place(this.id, this.name, this.detail, this.point);

  final String id;
  final String name;
  final String detail;
  final GeoPoint point;
}

/// Well-known places in Huamanga (RN-27).
///
/// Coordinates are approximate and must be checked on the ground before the
/// pilot. Later this list moves to Firestore so support can edit it
/// (RF-S29) without shipping a new app version.
const huamangaPlaces = <Place>[
  Place(
    'plaza',
    'Plaza Mayor de Huamanga',
    'Centro histórico',
    GeoPoint(-13.16055, -74.22567),
  ),
  Place(
    'santa_clara',
    'Mercado Santa Clara',
    'Jr. Grau',
    GeoPoint(-13.16433, -74.22394),
  ),
  Place(
    'unsch',
    'UNSCH · Ciudad Universitaria',
    'Av. Independencia',
    GeoPoint(-13.14670, -74.21230),
  ),
  Place(
    'terminal',
    'Terminal Terrestre',
    'Pampa del Arco',
    GeoPoint(-13.14630, -74.22550),
  ),
  Place(
    'airport',
    'Aeropuerto Alfredo Mendívil',
    'Av. Castilla',
    GeoPoint(-13.15480, -74.20430),
  ),
  Place(
    'hospital',
    'Hospital Regional',
    'Av. Independencia',
    GeoPoint(-13.15560, -74.21750),
  ),
  Place(
    'acuchimay',
    'Mirador de Acuchimay',
    'Carmen Alto',
    GeoPoint(-13.17180, -74.22900),
  ),
  Place(
    'santa_ana',
    'Barrio de Santa Ana',
    'Plazuela de Santa Ana',
    GeoPoint(-13.16720, -74.22810),
  ),
  Place(
    'magdalena',
    'Óvalo de la Magdalena',
    'Av. Cusco',
    GeoPoint(-13.16310, -74.21580),
  ),
  Place(
    'carmen_alto',
    'Carmen Alto',
    'Plaza de Carmen Alto',
    GeoPoint(-13.17450, -74.23300),
  ),
  Place(
    'san_juan',
    'San Juan Bautista',
    'Plaza de San Juan',
    GeoPoint(-13.17600, -74.21800),
  ),
  Place(
    'nazareno',
    'Jesús Nazareno',
    'Plaza de Jesús Nazareno',
    GeoPoint(-13.14800, -74.21750),
  ),
];
