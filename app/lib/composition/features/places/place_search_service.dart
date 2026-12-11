import 'package:motoya/data/features/places/place_search_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:motoya/config/map_config.dart';
import 'package:motoya/domain/features/places/place_search_service.dart';

final placeSearchServiceProvider = Provider<PlaceSearchService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final photon = modulePlaceSearchServicePhotonUrl.isEmpty
      ? PhotonPlaceSearchService(client)
      : PhotonPlaceSearchService(
          client,
          baseUrl: modulePlaceSearchServicePhotonUrl,
        );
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
