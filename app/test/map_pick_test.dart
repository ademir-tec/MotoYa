import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/passenger/huamanga_map.dart';
import 'package:motoya/features/places/geocoding_service.dart';
import 'package:motoya/features/places/map_pick_screen.dart';
import 'package:motoya/features/places/place.dart';

const _point = GeoPoint(-13.158, -74.223);

class _FixedGeocoding implements GeocodingService {
  @override
  Future<Place> reverse(GeoPoint point) async =>
      Place('map:x', 'Avenida Mariscal Cáceres', 'Urbanización Cercado', point);
}

void main() {
  group('address from Photon', () {
    test('a street shows its name and number', () {
      final place = placeFromPhoton({
        'type': 'street',
        'osm_key': 'highway',
        'name': 'Jirón Asamblea',
        'housenumber': '250',
        'locality': 'Cercado',
      }, _point);
      expect(place.name, 'Jirón Asamblea 250');
      expect(place.detail, 'Cercado');
      expect(place.point, _point);
    });

    test('a named place shows its name and street', () {
      final place = placeFromPhoton({
        'type': 'house',
        'osm_key': 'amenity',
        'name': 'Mercado Santa Clara',
        'street': 'Jirón Grau',
        'district': 'Ayacucho',
      }, _point);
      expect(place.name, 'Mercado Santa Clara');
      expect(place.detail, 'Ayacucho · Jirón Grau');
    });

    test('without data it still names the point', () {
      expect(placeFromPhoton({}, _point).name, 'Punto elegido en el mapa');
    });

    test('Photon reverse is parsed from GeoJSON', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/reverse');
        return http.Response(
          jsonEncode({
            'features': [
              {
                'properties': {
                  'type': 'street',
                  'name': 'Avenida Mariscal Cáceres',
                  'locality': 'Urbanización Cercado',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final place = await PhotonGeocodingService(client).reverse(_point);
      expect(place.name, 'Avenida Mariscal Cáceres');
    });

    test('without internet it names the closest known place', () async {
      final client = MockClient((_) async => http.Response('', 503));
      final place = await FallbackGeocodingService(
        PhotonGeocodingService(client),
      ).reverse(const GeoPoint(-13.1606, -74.2257));
      expect(place.name, 'Punto elegido en el mapa');
      expect(place.detail, 'Plaza Mayor de Huamanga');
    });
  });

  group('pick on the map (RN-27)', () {
    setUpAll(() {
      GoogleFonts.config.allowRuntimeFetching = false;
      debugReplaceMapWithPlaceholder = true;
    });

    Future<Place?> open(WidgetTester tester, GeoPoint start) async {
      Place? picked;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            geocodingServiceProvider.overrideWithValue(_FixedGeocoding()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => picked = await Navigator.push<Place>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        MapPickScreen(start: start, forPickup: false),
                  ),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return picked;
    }

    testWidgets('shows the address and returns it', (tester) async {
      await open(tester, _point);
      expect(find.text('Avenida Mariscal Cáceres'), findsOneWidget);
      expect(find.text('Urbanización Cercado'), findsOneWidget);
      await tester.tap(find.text('Confirmar destino'));
      await tester.pumpAndSettle();
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('refuses points outside Huamanga', (tester) async {
      await open(tester, const GeoPoint(-12.05, -77.04)); // Lima
      expect(
        find.text('Este punto está fuera de la zona de MotoYa'),
        findsOneWidget,
      );
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });
  });
}
