import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/features/places/place.dart';

void main() {
  test('the whole city of Huamanga is inside', () {
    const inside = {
      'Plaza Mayor': GeoPoint(-13.1588, -74.2243),
      'Aeropuerto': GeoPoint(-13.1548, -74.2044),
      'Mollepata': GeoPoint(-13.1440, -74.2330),
      'Carmen Alto': GeoPoint(-13.1790, -74.2240),
      'Terminal Sur': GeoPoint(-13.1725, -74.2146),
      'Puerta 1 de la UNSCH': GeoPoint(-13.1478, -74.2207),
    };
    for (final e in inside.entries) {
      expect(serviceAreaOf(e.value)?.name, 'Huamanga', reason: e.key);
    }
    // Every well-known place the app offers is inside too, each once.
    for (final p in huamangaPlaces) {
      expect(inServiceArea(p.point), isTrue, reason: p.name);
    }
    expect(
      huamangaPlaces.map((p) => p.id).toSet(),
      hasLength(huamangaPlaces.length),
    );
    // The busy places the owner asked for (30 Sep 2026).
    for (final id in [
      'mariscal_caceres',
      'fatima',
      'san_juan_bosco',
      'froebel',
      'pontificia',
      'cesde',
      'skate_park',
      'estadio_americas',
    ]) {
      expect(huamangaPlaces.where((p) => p.id == id), hasLength(1), reason: id);
    }
  });

  test('other towns and cities are outside (the owner, 29 Sep 2026)', () {
    const outside = {
      'Quinua': GeoPoint(-13.0500, -74.1400),
      'Huanta': GeoPoint(-12.9355, -74.2479),
      'Cangallo': GeoPoint(-13.6290, -74.1440),
      'Lima': GeoPoint(-12.0464, -77.0428),
    };
    for (final e in outside.entries) {
      expect(inServiceArea(e.value), isFalse, reason: e.key);
    }
    expect(outsideServiceArea, contains('Huamanga'));
  });
}
