import 'package:motoya/data/features/places/routing_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:motoya/data/features/places/google_services.dart';
import 'package:motoya/config/map_config.dart';
import 'package:motoya/domain/features/places/routing_service.dart';
import 'package:motoya/composition/runtime.dart';
import 'package:motoya/data/features/places/server_routing_service.dart';

final passengerRoutingServiceProvider = Provider<RoutingService>(
  (ref) => liveServerEnabled
      ? ServerRoutingService()
      : ref.watch(routingServiceProvider),
);

/// Google when a key is configured; if it fails, MotoYa's GraphHopper (or
/// the OSRM demo while developing), so routes still follow the streets;
/// the straight-line estimate only when every router fails.
final routingServiceProvider = Provider<RoutingService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final RoutingService free = moduleRoutingServiceGraphHopperUrl.isEmpty
      ? OsrmRoutingService(client)
      : GraphHopperRoutingService(moduleRoutingServiceGraphHopperUrl, client);
  final streets = FallbackRoutingService(free, EstimatedRoutingService());
  if (!useGoogleMaps) return streets;
  return FallbackRoutingService(
    GoogleRoutesService(
      client,
      apiKey: googleMapsApiKey,
      twoWheeler: googleTwoWheelerRoutes,
      androidPackage: googleAndroidPackageHeader,
      androidCertSha1: googleAndroidCertHeader,
    ),
    streets,
  );
});
