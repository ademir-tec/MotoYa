import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/map_config.dart';
import 'place.dart';

/// One line of the search results while the passenger types (RN-27).
class PlaceSuggestion {
  const PlaceSuggestion({
    required this.id,
    required this.title,
    required this.detail,
    this.point,
  });

  /// The provider's id: Google's place id, or the point for Photon.
  final String id;
  final String title;
  final String detail;

  /// Known right away for Photon; Google gives it only on [resolve].
  final GeoPoint? point;
}

/// Searches addresses and places of Huamanga as the passenger types.
/// Google bills Autocomplete per session: typing and the final choice
/// share one [session] token, so a whole search costs one lookup.
abstract interface class PlaceSearchService {
  Future<List<PlaceSuggestion>> suggest(
    String query, {
    required String session,
  });

  /// The chosen suggestion as a place with its point.
  Future<Place> resolve(PlaceSuggestion suggestion, {required String session});
}

/// A new session token for [PlaceSearchService]: one per opened search.
String newSearchSession([math.Random? random]) {
  final rng = random ?? math.Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // UUID version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// Google Places API (New): Autocomplete, then Place Details for the
/// chosen one, both inside the service area around the Plaza Mayor.
class GooglePlaceSearchService implements PlaceSearchService {
  GooglePlaceSearchService(
    this.client, {
    required this.apiKey,
    this.androidPackage,
    this.androidCertSha1,
  });

  final http.Client client;
  final String apiKey;

  /// Only needed when the key is restricted to the Android app.
  final String? androidPackage;
  final String? androidCertSha1;

  Map<String, String> _headers(String fieldMask) => {
    'Content-Type': 'application/json',
    'X-Goog-Api-Key': apiKey,
    'X-Goog-FieldMask': fieldMask,
    'X-Android-Package': ?androidPackage,
    'X-Android-Cert': ?androidCertSha1,
  };

  @override
  Future<List<PlaceSuggestion>> suggest(
    String query, {
    required String session,
  }) async {
    final uri = Uri.https('places.googleapis.com', '/v1/places:autocomplete');
    final response = await client.post(
      uri,
      headers: _headers(
        'suggestions.placePrediction.placeId,'
        'suggestions.placePrediction.structuredFormat',
      ),
      body: jsonEncode({
        'input': query,
        'sessionToken': session,
        'languageCode': 'es',
        'regionCode': 'pe',
        'includedRegionCodes': ['pe'],
        'locationRestriction': {
          'rectangle': {
            'low': {
              'latitude': serviceCenter.lat - _areaDegrees,
              'longitude': serviceCenter.lng - _areaDegrees,
            },
            'high': {
              'latitude': serviceCenter.lat + _areaDegrees,
              'longitude': serviceCenter.lng + _areaDegrees,
            },
          },
        },
      }),
    );
    if (response.statusCode != 200) {
      throw http.ClientException(
        'Places ${response.statusCode}: ${response.body}',
        uri,
      );
    }
    return googleSuggestionsFromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  @override
  Future<Place> resolve(
    PlaceSuggestion suggestion, {
    required String session,
  }) async {
    final uri = Uri.https(
      'places.googleapis.com',
      '/v1/places/${suggestion.id}',
      {'sessionToken': session, 'languageCode': 'es'},
    );
    final response = await client.get(uri, headers: _headers('location'));
    if (response.statusCode != 200) {
      throw http.ClientException('Places ${response.statusCode}', uri);
    }
    final body =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final location = body['location'] as Map<String, dynamic>;
    return Place(
      'google:${suggestion.id}',
      suggestion.title,
      suggestion.detail,
      GeoPoint(
        (location['latitude'] as num).toDouble(),
        (location['longitude'] as num).toDouble(),
      ),
    );
  }
}

/// About 11 km in each direction around the Plaza Mayor.
const _areaDegrees = 0.1;

/// Suggestions from a Places Autocomplete answer. "Ayacucho, Perú" is
/// dropped from the second line: every result is in Huamanga.
List<PlaceSuggestion> googleSuggestionsFromJson(Map<String, dynamic> body) {
  final suggestions = (body['suggestions'] as List? ?? const [])
      .cast<Map<String, dynamic>>();
  return [
    for (final s in suggestions)
      if (s['placePrediction'] case final Map<String, dynamic> p)
        PlaceSuggestion(
          id: p['placeId'] as String,
          title: _text(p['structuredFormat'], 'mainText') ?? 'Lugar',
          detail: _shortDetail(_text(p['structuredFormat'], 'secondaryText')),
        ),
  ];
}

String? _text(Object? format, String key) {
  if (format is! Map) return null;
  final value = format[key];
  return value is Map ? value['text'] as String? : null;
}

String _shortDetail(String? detail) {
  if (detail == null) return 'Huamanga';
  final parts = detail
      .split(',')
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty && p != 'Perú' && p != 'Peru')
      .where((p) => !RegExp(r'^Ayacucho( \d+)?$').hasMatch(p))
      .toList();
  return parts.isEmpty ? 'Huamanga' : parts.join(', ');
}

/// Photon search, the free fallback. Results come with their point, so
/// [resolve] needs no second request.
class PhotonPlaceSearchService implements PlaceSearchService {
  PhotonPlaceSearchService(this.client, {this.baseUrl = _publicPhoton});

  static const _publicPhoton = 'https://photon.komoot.io';

  final http.Client client;
  final String baseUrl;

  @override
  Future<List<PlaceSuggestion>> suggest(
    String query, {
    required String session,
  }) async {
    final uri = Uri.parse('$baseUrl/api').replace(
      queryParameters: {
        'q': query,
        'lat': '${serviceCenter.lat}',
        'lon': '${serviceCenter.lng}',
        'limit': '8',
        'bbox': [
          serviceCenter.lng - _areaDegrees,
          serviceCenter.lat - _areaDegrees,
          serviceCenter.lng + _areaDegrees,
          serviceCenter.lat + _areaDegrees,
        ].join(','),
      },
    );
    final response = await client.get(
      uri,
      headers: {'User-Agent': 'MotoYa/1.0 (motoya.pe)'},
    );
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', uri);
    }
    return photonSuggestionsFromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  @override
  Future<Place> resolve(
    PlaceSuggestion suggestion, {
    required String session,
  }) async => Place(
    'photon:${suggestion.id}',
    suggestion.title,
    suggestion.detail,
    suggestion.point!,
  );
}

List<PlaceSuggestion> photonSuggestionsFromJson(Map<String, dynamic> body) {
  final features = (body['features'] as List? ?? const [])
      .cast<Map<String, dynamic>>();
  final seen = <String>{};
  final out = <PlaceSuggestion>[];
  for (final f in features) {
    final p = f['properties'] as Map<String, dynamic>;
    final coords = (f['geometry'] as Map<String, dynamic>)['coordinates'];
    if (coords is! List || coords.length < 2) continue;
    String? field(String key) {
      final v = p[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    final street = field('street');
    final number = field('housenumber');
    final title =
        field('name') ?? (street == null ? null : [street, ?number].join(' '));
    if (title == null) continue;
    final detail = [
      if (field('name') != null) street,
      field('district') ?? field('locality'),
    ].whereType<String>().join(' · ');
    final point = GeoPoint(
      (coords[1] as num).toDouble(),
      (coords[0] as num).toDouble(),
    );
    // Photon repeats a street once per segment.
    if (!seen.add('$title|$detail')) continue;
    out.add(
      PlaceSuggestion(
        id: '${p['osm_type']}${p['osm_id']}',
        title: title,
        detail: detail.isEmpty ? 'Huamanga' : detail,
        point: point,
      ),
    );
  }
  return out;
}

/// Tries [primary]; on an error or a slow answer, [next]. A suggestion is
/// resolved by the service that gave it.
class FallbackPlaceSearchService implements PlaceSearchService {
  FallbackPlaceSearchService(this.primary, {required this.next});

  final PlaceSearchService primary;
  final PlaceSearchService next;

  /// Suggestions that came from [next].
  final _fromNext = <String>{};

  @override
  Future<List<PlaceSuggestion>> suggest(
    String query, {
    required String session,
  }) async {
    try {
      return await primary
          .suggest(query, session: session)
          .timeout(const Duration(seconds: 5));
    } on Object {
      final results = await next.suggest(query, session: session);
      _fromNext.addAll(results.map((s) => s.id));
      return results;
    }
  }

  @override
  Future<Place> resolve(
    PlaceSuggestion suggestion, {
    required String session,
  }) => _fromNext.contains(suggestion.id) || suggestion.point != null
      ? next.resolve(suggestion, session: session)
      : primary.resolve(suggestion, session: session);
}

const _photonUrl = String.fromEnvironment('PHOTON_URL');

final placeSearchServiceProvider = Provider<PlaceSearchService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final photon = _photonUrl.isEmpty
      ? PhotonPlaceSearchService(client)
      : PhotonPlaceSearchService(client, baseUrl: _photonUrl);
  if (!useGoogleMaps) return photon;
  return FallbackPlaceSearchService(
    GooglePlaceSearchService(
      client,
      apiKey: googleMapsApiKey,
      androidPackage: googleAndroidPackageHeader,
      androidCertSha1: googleAndroidCertHeader,
    ),
    next: photon,
  );
});
