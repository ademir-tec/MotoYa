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

  /// Compass direction to [other] in degrees: 0 north, 90 east.
  double headingTo(GeoPoint other) {
    double rad(double deg) => deg * math.pi / 180;
    final dLng = rad(other.lng - lng);
    final y = math.sin(dLng) * math.cos(rad(other.lat));
    final x =
        math.cos(rad(lat)) * math.sin(rad(other.lat)) -
        math.sin(rad(lat)) * math.cos(rad(other.lat)) * math.cos(dLng);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }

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

/// Length of [path] in kilometres.
double pathLengthKm(List<GeoPoint> path) =>
    [for (var i = 1; i < path.length; i++) path[i - 1].distanceKmTo(path[i])]
        .fold(0.0, (a, b) => a + b);

/// Where [point] falls on [path]: how far along it (km from the start) and
/// how far off it (km to the closest point of the path).
({double alongKm, double offKm}) projectOnPath(
  List<GeoPoint> path,
  GeoPoint point,
) {
  var best = (alongKm: 0.0, offKm: path.first.distanceKmTo(point));
  var walked = 0.0;
  for (var i = 1; i < path.length; i++) {
    final a = path[i - 1];
    final b = path[i];
    final leg = a.distanceKmTo(b);
    // Flat projection: fine at the scale of city blocks.
    final kx = math.cos(a.lat * math.pi / 180);
    final dx = (b.lng - a.lng) * kx;
    final dy = b.lat - a.lat;
    final px = (point.lng - a.lng) * kx;
    final py = point.lat - a.lat;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : ((px * dx + py * dy) / len2).clamp(0.0, 1.0);
    final off = a.lerpTo(b, t).distanceKmTo(point);
    if (off < best.offKm) best = (alongKm: walked + leg * t, offKm: off);
    walked += leg;
  }
  return best;
}

/// The point [km] from the start of [path], walking along it.
GeoPoint pointAtKm(List<GeoPoint> path, double km) {
  final total = pathLengthKm(path);
  return pointAlong(path, total == 0 ? 1 : km / total);
}

/// The part of [path] still ahead of [at], starting at its closest point:
/// the line behind a moving motorbike disappears as it goes.
List<GeoPoint> pathAhead(List<GeoPoint> path, GeoPoint at) {
  if (path.length < 2) return path;
  final along = projectOnPath(path, at).alongKm;
  final ahead = [pointAtKm(path, along)];
  var walked = 0.0;
  for (var i = 1; i < path.length; i++) {
    walked += path[i - 1].distanceKmTo(path[i]);
    if (walked > along) ahead.add(path[i]);
  }
  return ahead;
}

class Place {
  const Place(this.id, this.name, this.detail, this.point);

  final String id;
  final String name;
  final String detail;
  final GeoPoint point;

  /// One of the passenger's saved places ("Casa"): [name] is theirs and
  /// [detail] holds the address.
  bool get isSaved => id.startsWith(savedPlaceIdPrefix);

  /// What the driver reads: the exact address. A saved place's own name
  /// ("Casa", "Mamá") stays with the passenger (the owner, 29 Sep 2026).
  String get address => isSaved && detail.isNotEmpty ? detail : name;
}

/// Ids of the passenger's saved places start with this.
const savedPlaceIdPrefix = 'saved-';

/// A city where MotoYa works: a circle around its main square.
class ServiceArea {
  const ServiceArea(this.name, this.center, this.radiusKm);

  final String name;
  final GeoPoint center;
  final double radiusKm;

  bool contains(GeoPoint point) => point.distanceKmTo(center) <= radiusKm;
}

/// Where MotoYa works. It starts in Huamanga only (the owner, 29 Sep 2026):
/// 7 km around the Plaza Mayor take in the whole city (Carmen Alto, San Juan
/// Bautista, Jesús Nazareno, Andrés Avelino Cáceres, the airport and both
/// terminals) but not Quinua (15 km), Huanta (25 km) or Cangallo (53 km).
/// Another city is one more entry here and in functions/src/trips.ts.
const serviceAreas = [
  ServiceArea('Huamanga', GeoPoint(-13.16055, -74.22567), 7),
];

/// Where searches look first: the first city.
final serviceCenter = serviceAreas.first.center;

/// The city [point] is in, or null outside every one.
ServiceArea? serviceAreaOf(GeoPoint point) {
  for (final area in serviceAreas) {
    if (area.contains(point)) return area;
  }
  return null;
}

bool inServiceArea(GeoPoint point) => serviceAreaOf(point) != null;

/// What the passenger reads when a point is outside.
const outsideServiceArea =
    'MotoYa por ahora solo funciona dentro de la ciudad de Huamanga';

/// Well-known places in Huamanga (RN-27).
///
/// Coordinates checked on 26 and 30 Sep 2026 against Google and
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
  // Schools, institutes, stadiums and markets where many people come and
  // go (the owner, 30 Sep 2026). Checked with Google Places and
  // OpenStreetMap on 30 Sep 2026.
  Place(
    'mariscal_caceres',
    'Colegio Mariscal Cáceres',
    'Av. Independencia 502',
    GeoPoint(-13.14984, -74.22301),
  ),
  Place(
    'fatima',
    'Colegio Nuestra Señora de Fátima',
    'Jr. Corcovado',
    GeoPoint(-13.16487, -74.22641),
  ),
  Place(
    'san_juan_bosco',
    'Colegio San Juan Bosco',
    'Jr. Cusco 145',
    GeoPoint(-13.16001, -74.22432),
  ),
  Place(
    'froebel',
    'Colegio Federico Froebel',
    'Av. Los Pinos 100',
    GeoPoint(-13.14893, -74.22811),
  ),
  Place(
    'mercedes',
    'Colegio Nuestra Señora de las Mercedes',
    'Jr. Arica 498',
    GeoPoint(-13.16202, -74.21075),
  ),
  Place(
    'pontificia',
    'Instituto La Pontificia',
    'Av. Las Casuarinas 255',
    GeoPoint(-13.16305, -74.21415),
  ),
  Place(
    'cesde',
    'Instituto CESDE',
    'Jr. Huaraz 100, Carmen Alto',
    GeoPoint(-13.17441, -74.22090),
  ),
  Place(
    'skate_park',
    'Skate Park',
    'Av. 9 de Diciembre 189',
    GeoPoint(-13.17329, -74.20342),
  ),
  Place(
    'estadio_americas',
    'Estadio Las Américas',
    'Av. Las Américas, San Juan Bautista',
    GeoPoint(-13.17203, -74.21001),
  ),
  Place(
    'estadio_cumana',
    'Estadio Ciudad de Cumaná',
    'Av. Universitaria',
    GeoPoint(-13.15163, -74.21998),
  ),
  Place(
    'mercado_nery',
    'Mercado Nery García Zárate',
    'Jr. Nery García Zárate',
    GeoPoint(-13.14955, -74.23005),
  ),
  Place(
    'plaza_vea',
    'Plaza Vea',
    'Av. Cusco 385, San Juan Bautista',
    GeoPoint(-13.16991, -74.21054),
  ),
  Place(
    'essalud',
    'Hospital de EsSalud',
    'Jr. Pacífico, San Juan Bautista',
    GeoPoint(-13.17530, -74.20110),
  ),
];
