import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'place.dart';

/// Why the phone's position is not available.
enum LocationProblem {
  /// Location is turned off in the phone's settings.
  serviceOff('Activa la ubicación de tu celular'),

  /// The passenger said no this time; asking again is allowed.
  denied('Permite el acceso a tu ubicación para usarla'),

  /// The passenger said "don't ask again"; only the app settings can fix it.
  deniedForever('Activa el permiso de ubicación de MotoYa en Ajustes');

  const LocationProblem(this.message);

  final String message;
}

/// Either a position or the reason there is none.
typedef LocationResult = ({GeoPoint? point, LocationProblem? problem});

/// The phone's GPS, only while the app is open (RF-P03). Asks for the
/// permission the first time it is needed.
abstract interface class LocationService {
  Future<LocationResult> current();

  /// Opens the phone's settings where the passenger can fix [problem].
  Future<void> openSettings(LocationProblem problem);
}

class GeolocatorLocationService implements LocationService {
  @override
  Future<LocationResult> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return (point: null, problem: LocationProblem.serviceOff);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    switch (permission) {
      case LocationPermission.denied:
        return (point: null, problem: LocationProblem.denied);
      case LocationPermission.deniedForever:
        return (point: null, problem: LocationProblem.deniedForever);
      case LocationPermission.whileInUse:
      case LocationPermission.always:
      case LocationPermission.unableToDetermine:
        break;
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: _settings(),
      );
      return (point: GeoPoint(p.latitude, p.longitude), problem: null);
    } on Exception {
      // No fix in time (indoors, weak signal): the last known one is close
      // enough to start from; the passenger can still move the pin.
      final last = await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: true,
      );
      return last == null
          ? (point: null, problem: LocationProblem.serviceOff)
          : (point: GeoPoint(last.latitude, last.longitude), problem: null);
    }
  }

  /// On Android, the plain location manager: Google's fused provider asks
  /// to turn on "Location Accuracy" first, and fails if the passenger says
  /// no. The GPS alone is precise enough to start a pickup.
  LocationSettings _settings() {
    const timeLimit = Duration(seconds: 10);
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: timeLimit,
        forceLocationManager: true,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: timeLimit,
    );
  }

  @override
  Future<void> openSettings(LocationProblem problem) async {
    if (problem == LocationProblem.serviceOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }
}

final locationServiceProvider = Provider<LocationService>(
  (ref) => GeolocatorLocationService(),
);
