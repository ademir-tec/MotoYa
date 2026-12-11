import 'dart:async';

import 'package:motoya/domain/features/places/place.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:motoya/domain/features/places/geocoding_service.dart';

/// The Photon API, by default the public komoot instance, which allows

/// light use for development. `--dart-define=PHOTON_URL=...` switches to

/// MotoYa's own server.

class PhotonGeocodingService implements GeocodingService {
  PhotonGeocodingService(this.client, {this.baseUrl = _publicPhoton});

  static const _publicPhoton = 'https://photon.komoot.io';

  final http.Client client;

  final String baseUrl;

  @override
  Future<Place> reverse(GeoPoint point) async {
    final uri = Uri.parse(
      '$baseUrl/reverse',
    ).replace(queryParameters: {'lat': '${point.lat}', 'lon': '${point.lng}'});

    final response = await client.get(
      uri,

      headers: {'User-Agent': 'MotoYa/1.0 (motoya.pe)'},
    );

    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}', uri);
    }

    // Street names carry accents; do not trust the charset header.

    final body =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;

    final features = (body['features'] as List).cast<Map<String, dynamic>>();

    if (features.isEmpty) throw StateError('No address');

    return placeFromPhoton(
      features.first['properties'] as Map<String, dynamic>,

      point,
    );
  }
}

/// Answers with [placeNear] when the service fails or is slow.

class FallbackGeocodingService implements GeocodingService {
  FallbackGeocodingService(this.primary, {this.next});

  final GeocodingService primary;

  /// Tried when [primary] fails; [placeNear] when there is none.

  final GeocodingService? next;

  @override
  Future<Place> reverse(GeoPoint point) async {
    try {
      return await primary.reverse(point).timeout(const Duration(seconds: 6));
    } on Object catch (e) {
      // Only the message: a request URL would carry the API key.

      if (kDebugMode) {
        debugPrint(
          'Geocoding failed (${primary.runtimeType}): '
          '${e is http.ClientException ? e.message : e}',
        );
      }

      final next = this.next;

      return next == null ? placeNear(point) : next.reverse(point);
    }
  }
}

/// "Avenida Mariscal Cáceres 250" in "Urbanización Cercado". The point is

/// where the passenger left the pin, not where Photon found the street.

Place placeFromPhoton(Map<String, dynamic> p, GeoPoint point) {
  String? field(String key) {
    final value = p[key];

    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  final street = field('street');

  final number = field('housenumber');

  final name = field('name');

  final isStreet = p['type'] == 'street' || p['osm_key'] == 'highway';

  final title = switch ((name, street)) {
    (final n?, _) when isStreet => [n, ?number].join(' '),

    (final n?, _) => n,

    (null, final s?) => [s, ?number].join(' '),

    _ => unnamedPointTitle,
  };

  final detail = [
    field('locality') ?? field('district'),

    if (!isStreet && name != null) street,
  ].whereType<String>().join(' · ');

  return Place(
    'map:${point.lat.toStringAsFixed(6)},${point.lng.toStringAsFixed(6)}',

    title,

    detail.isEmpty ? 'Huamanga' : detail,

    point,
  );
}

const moduleGeocodingServicePhotonUrl = String.fromEnvironment('PHOTON_URL');
