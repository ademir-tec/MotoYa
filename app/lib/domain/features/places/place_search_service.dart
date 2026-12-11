import 'dart:async';
import 'dart:math' as math;

import 'package:motoya/domain/features/places/place.dart';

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
