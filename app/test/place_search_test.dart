import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motoya/core/theme/app_theme.dart';
import 'package:motoya/features/passenger/place_picker_sheet.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/places/place_search_service.dart';

class _FakeSearch implements PlaceSearchService {
  final sessions = <String>{};
  var resolved = 0;

  @override
  Future<List<PlaceSuggestion>> suggest(
    String query, {
    required String session,
  }) async {
    sessions.add(session);
    return const [
      PlaceSuggestion(id: 'g1', title: 'Jirón Asamblea 250', detail: 'Cercado'),
      PlaceSuggestion(id: 'g2', title: 'Jirón Lima 120', detail: 'Lima'),
    ];
  }

  @override
  Future<Place> resolve(
    PlaceSuggestion suggestion, {
    required String session,
  }) async {
    sessions.add(session);
    resolved++;
    return suggestion.id == 'g2'
        // Jirón Lima in Lima, far outside Huamanga.
        ? Place(
            'google:g2',
            suggestion.title,
            suggestion.detail,
            const GeoPoint(-12.05, -77.04),
          )
        : Place(
            'google:g1',
            suggestion.title,
            suggestion.detail,
            const GeoPoint(-13.159, -74.224),
          );
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('Google Places (New)', () {
    test('suggestions drop "Ayacucho, Perú" from the second line', () {
      final list = googleSuggestionsFromJson({
        'suggestions': [
          {
            'placePrediction': {
              'placeId': 'abc',
              'structuredFormat': {
                'mainText': {'text': 'Jirón Asamblea 250'},
                'secondaryText': {'text': 'Ayacucho 05003, Ayacucho, Perú'},
              },
            },
          },
          {
            'placePrediction': {
              'placeId': 'def',
              'structuredFormat': {
                'mainText': {'text': 'Mercado Santa Clara'},
                'secondaryText': {'text': 'Jirón Santa Clara, Ayacucho, Perú'},
              },
            },
          },
          {'queryPrediction': {}},
        ],
      });
      expect(list.map((s) => s.id), ['abc', 'def']);
      expect(list.first.detail, 'Huamanga');
      expect(list.last.detail, 'Jirón Santa Clara');
    });

    test('autocomplete and details share the session token', () async {
      final seen = <Uri>[];
      String? bodySession;
      final client = MockClient((request) async {
        seen.add(request.url);
        if (request.method == 'POST') {
          bodySession =
              (jsonDecode(request.body) as Map<String, dynamic>)['sessionToken']
                  as String;
          expect(request.headers['X-Android-Package'], 'pe.motoya.motoya');
          return http.Response(
            jsonEncode({
              'suggestions': [
                {
                  'placePrediction': {
                    'placeId': 'abc',
                    'structuredFormat': {
                      'mainText': {'text': 'Jirón Asamblea 250'},
                    },
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode({
            'location': {'latitude': -13.159, 'longitude': -74.224},
          }),
          200,
        );
      });
      final service = GooglePlaceSearchService(
        client,
        apiKey: 'test',
        androidPackage: 'pe.motoya.motoya',
        androidCertSha1: 'AB12',
      );
      final session = newSearchSession();
      final found = await service.suggest('asamblea', session: session);
      final place = await service.resolve(found.single, session: session);
      expect(bodySession, session);
      expect(seen.last.queryParameters['sessionToken'], session);
      expect(place.id, 'google:abc');
      expect(place.point, const GeoPoint(-13.159, -74.224));
    });

    test('session tokens are UUID v4 and new each time', () {
      final a = newSearchSession();
      expect(
        a,
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab]')),
      );
      expect(newSearchSession(), isNot(a));
    });
  });

  test('Photon results carry their point and skip repeated streets', () {
    final list = photonSuggestionsFromJson({
      'features': [
        for (final id in [1, 2])
          {
            'geometry': {
              'coordinates': [-74.224, -13.159],
            },
            'properties': {
              'osm_type': 'W',
              'osm_id': id,
              'name': 'Jirón Asamblea',
              'district': 'Cercado',
            },
          },
      ],
    });
    expect(list, hasLength(1));
    expect(list.single.point, const GeoPoint(-13.159, -74.224));
    expect(list.single.detail, 'Cercado');
  });

  test('when Google fails, Photon answers and resolves its own', () async {
    final photon = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'features': [
            {
              'geometry': {
                'coordinates': [-74.224, -13.159],
              },
              'properties': {'osm_type': 'N', 'osm_id': 7, 'name': 'Qosqo'},
            },
          ],
        }),
        200,
      ),
    );
    final service = FallbackPlaceSearchService(
      GooglePlaceSearchService(
        MockClient((_) async => http.Response('blocked', 403)),
        apiKey: 'test',
      ),
      next: PhotonPlaceSearchService(photon),
    );
    final found = await service.suggest('qosqo', session: 's');
    final place = await service.resolve(found.single, session: 's');
    expect(place.name, 'Qosqo');
    expect(place.id, 'photon:N7');
  });

  testWidgets('typing finds addresses; outside Huamanga is refused', (
    tester,
  ) async {
    final search = _FakeSearch();
    Place? chosen;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [placeSearchServiceProvider.overrideWithValue(search)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => chosen = await showPlacePicker(
                  context,
                  title: '¿A dónde vas?',
                  mapStart: serviceCenter,
                  forPickup: false,
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'jir');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();
    expect(find.text('DIRECCIONES'), findsOneWidget);
    expect(find.text('Jirón Asamblea 250'), findsOneWidget);

    await tester.tap(find.text('Jirón Lima 120'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Ese lugar está fuera de la zona de servicio'), findsOne);

    await tester.tap(find.text('Jirón Asamblea 250'));
    await tester.pumpAndSettle();
    expect(chosen?.name, 'Jirón Asamblea 250');
    expect(search.sessions, hasLength(1));
    expect(search.resolved, 2);
  });
}
