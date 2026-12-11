import 'package:motoya/data/features/places/geocoding_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:motoya/data/features/places/google_services.dart';
import 'package:motoya/config/map_config.dart';
import 'package:motoya/domain/features/places/geocoding_service.dart';

final geocodingServiceProvider = Provider<GeocodingService>((ref) {
  final client = http.Client();

  ref.onDispose(client.close);

  final photon = moduleGeocodingServicePhotonUrl.isEmpty
      ? PhotonGeocodingService(client)
      : PhotonGeocodingService(
          client,
          baseUrl: moduleGeocodingServicePhotonUrl,
        );

  // Google first when configured; Photon if it fails; the closest known

  // place if both fail.

  return FallbackGeocodingService(
    useGoogleMaps
        ? FallbackGeocodingService(
            GoogleGeocodingService(
              client,

              apiKey: googleMapsApiKey,

              androidPackage: googleAndroidPackageHeader,

              androidCertSha1: googleAndroidCertHeader,
            ),

            next: photon,
          )
        : photon,
  );
});
