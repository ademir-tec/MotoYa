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

  /// The point a fraction [t] of the way to [other] (straight line).
  GeoPoint lerpTo(GeoPoint other, double t) =>
      GeoPoint(lat + (other.lat - lat) * t, lng + (other.lng - lng) * t);

  /// The point [km] away in the direction [bearing] (radians, 0 = east).
  GeoPoint offsetKm(double km, double bearing) => GeoPoint(
    lat + km / 110.574 * math.sin(bearing),
    lng + km / (111.320 * math.cos(lat * math.pi / 180)) * math.cos(bearing),
  );

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lat == lat && other.lng == lng;

  @override
  int get hashCode => Object.hash(lat, lng);
}

/// The point a fraction [t] (0 to 1) of the way along [path], measured by
/// distance.
GeoPoint pointAlong(List<GeoPoint> path, double t) {
  if (path.length == 1 || t <= 0) return path.first;
  if (t >= 1) return path.last;
  final legs = [
    for (var i = 1; i < path.length; i++) path[i - 1].distanceKmTo(path[i]),
  ];
  var remaining = legs.fold(0.0, (a, b) => a + b) * t;
  for (var i = 0; i < legs.length; i++) {
    if (remaining <= legs[i] || i == legs.length - 1) {
      final f = legs[i] == 0 ? 1.0 : (remaining / legs[i]).clamp(0.0, 1.0);
      return path[i].lerpTo(path[i + 1], f);
    }
    remaining -= legs[i];
  }
  return path.last;
}

class Place {
  const Place(this.id, this.name, this.detail, this.point);

  final String id;
  final String name;
  final String detail;
  final GeoPoint point;
}

/// Where MotoYa works until support draws the service zones on the map
/// (RN-27, RF-S29): 10 km around the Plaza Mayor.
const serviceCenter = GeoPoint(-13.16055, -74.22567);
const serviceRadiusKm = 10.0;

bool inServiceArea(GeoPoint point) =>
    point.distanceKmTo(serviceCenter) <= serviceRadiusKm;

/// Well-known places in Huamanga (RN-27).
///
/// Coordinates checked on 26 Sep 2026 against Google Geocoding and
/// OpenStreetMap; still to confirm on the ground before the pilot. Later
/// this list moves to Firestore so support can edit it (RF-S29) without
/// shipping a new app version.
const huamangaPlaces = <Place>[
  Place(
    'plaza',
    'Plaza Mayor de Huamanga',
    'Centro histórico',
    GeoPoint(-13.16038, -74.22578),
  ),
  Place(
    'santa_clara',
    'Mercado Santa Clara',
    'Jr. Santa Clara',
    GeoPoint(-13.16364, -74.22807),
  ),
  Place(
    'unsch_puerta_1',
    'Puerta 1 de la UNSCH',
    'Av. Independencia 461',
    GeoPoint(-13.14864, -74.22277),
  ),
  Place(
    'unsch_puerta_2',
    'Puerta 2 de la UNSCH',
    'Av. Universitaria',
    GeoPoint(-13.15004, -74.22048),
  ),
  Place(
    'terminal',
    'Terminal Terrestre',
    'Emadi',
    GeoPoint(-13.13418, -74.23008),
  ),
  Place(
    'terminal_sur',
    'Terminal Sur',
    'Av. Cusco, San Juan Bautista',
    GeoPoint(-13.16954, -74.21141),
  ),
  Place(
    'airport',
    'Aeropuerto Alfredo Mendívil',
    'Av. Amancaes',
    GeoPoint(-13.15359, -74.20623),
  ),
  Place(
    'hospital',
    'Hospital Regional',
    'Av. Independencia',
    GeoPoint(-13.15128, -74.22337),
  ),
  Place(
    'acuchimay',
    'Mirador de Acuchimay',
    'Av. Los Libertadores, Carmen Alto',
    GeoPoint(-13.17158, -74.22178),
  ),
  Place(
    'santa_ana',
    'Barrio de Santa Ana',
    'Plazuela de Santa Ana',
    GeoPoint(-13.16974, -74.23055),
  ),
  Place(
    'magdalena',
    'Parque de la Magdalena',
    'Barrio de la Magdalena',
    GeoPoint(-13.15795, -74.22120),
  ),
  Place(
    'carmen_alto',
    'Carmen Alto',
    'Plaza de Carmen Alto',
    GeoPoint(-13.17572, -74.22637),
  ),
];
