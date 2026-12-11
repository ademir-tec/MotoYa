import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:motoya/domain/features/places/location_service.dart';
import 'package:motoya/domain/features/places/place.dart';

class GeolocatorLocationService implements LocationService {
  @override
  Future<bool> isGranted() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    final permission = await Geolocator.checkPermission();

    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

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
      // Capped here too: if the platform never answers, the driver gets

      // an error with "Ajustes" instead of an endless spinner.

      final p = await Geolocator.getCurrentPosition(
        locationSettings: _settings(),
      ).timeout(_timeLimit + const Duration(seconds: 2));

      return (point: GeoPoint(p.latitude, p.longitude), problem: null);
    } on Exception {
      // No fix in time (indoors, weak signal): the last known one is close

      // enough to start from; the passenger can still move the pin.

      final last = await _lastKnown();

      return last == null
          ? (point: null, problem: LocationProblem.serviceOff)
          : (point: GeoPoint(last.latitude, last.longitude), problem: null);
    }
  }

  @override
  Future<GeoPoint?> lastKnown() async {
    if (!await isGranted()) return null;

    final last = await _lastKnown();

    return last == null ? null : GeoPoint(last.latitude, last.longitude);
  }

  Future<Position?> _lastKnown() async {
    try {
      return await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: true,
      ).timeout(const Duration(seconds: 3));
    } on Exception {
      return null;
    }
  }

  static const _timeLimit = Duration(seconds: 10);

  /// On Android, the plain location manager: Google's fused provider asks

  /// to turn on "Location Accuracy" first, and fails if the passenger says

  /// no. The GPS alone is precise enough to start a pickup.

  LocationSettings _settings() {
    const timeLimit = _timeLimit;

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

class GeolocatorLocationTracker implements LocationTracker {
  /// Enough to keep nearby requests right without draining the battery

  /// (RNF-06).

  static const everyMeters = 20;

  @override
  Stream<GeoPoint> track() {
    final LocationSettings settings =
        defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,

            distanceFilter: everyMeters,

            forceLocationManager: true,

            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'MotoYa: estás en línea',

              notificationText:
                  'Usamos tu ubicación para enviarte solicitudes cercanas',

              notificationChannelName: 'Conductor en línea',

              enableWakeLock: true,

              setOngoing: true,
            ),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high,

            distanceFilter: everyMeters,
          );

    StreamSubscription<Position>? positions;
    StreamSubscription<ServiceStatus>? status;
    var stopped = false;
    late final StreamController<GeoPoint> controller;
    void fail(LocationProblem problem) {
      if (!stopped && !controller.isClosed) {
        controller.addError(LocationUnavailable(problem));
      }
    }

    Future<void> checkAvailability() async {
      try {
        if (!await Geolocator.isLocationServiceEnabled()) {
          fail(LocationProblem.serviceOff);
          return;
        }
        final permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.deniedForever) {
          fail(LocationProblem.deniedForever);
        } else if (permission == LocationPermission.denied) {
          fail(LocationProblem.denied);
        }
      } on Exception {
        fail(LocationProblem.serviceOff);
      }
    }

    controller = StreamController<GeoPoint>(
      onListen: () {
        status = Geolocator.getServiceStatusStream().listen((value) {
          if (value == ServiceStatus.disabled) fail(LocationProblem.serviceOff);
        }, onError: (Object _) => fail(LocationProblem.serviceOff));
        positions = Geolocator.getPositionStream(locationSettings: settings)
            .listen(
              (p) {
                if (!stopped) controller.add(GeoPoint(p.latitude, p.longitude));
              },
              onError: (Object error) => fail(
                error is PermissionDeniedException
                    ? LocationProblem.denied
                    : LocationProblem.serviceOff,
              ),
            );
        unawaited(checkAvailability());
      },
      onCancel: () async {
        stopped = true;
        await status?.cancel();
        await positions?.cancel();
      },
    );
    return controller.stream;
  }
}
