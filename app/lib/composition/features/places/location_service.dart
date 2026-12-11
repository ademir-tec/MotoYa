import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/features/places/location_service.dart';
import 'package:motoya/domain/features/places/location_service.dart';

final locationServiceProvider = Provider<LocationService>(
  (ref) => GeolocatorLocationService(),
);

final locationTrackerProvider = Provider<LocationTracker>(
  (ref) => GeolocatorLocationTracker(),
);
