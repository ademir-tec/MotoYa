import 'package:motoya/domain/features/places/place.dart';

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

  /// Whether the app may already read the position, without asking.
  Future<bool> isGranted();

  /// The phone's last known position, at once and without asking: a first
  /// pin while the fresh fix arrives. Null when there is none.
  Future<GeoPoint?> lastKnown();

  /// Opens the phone's settings where the passenger can fix [problem].
  Future<void> openSettings(LocationProblem problem);
}

/// Follows the driver while they are online (RF-C06). On Android it runs
/// as a foreground service with a fixed notification, so it keeps going
/// with the screen off without the "all the time" permission.
abstract interface class LocationTracker {
  /// A new point every [LocationTracker.everyMeters] or so, until the
  /// subscription is cancelled.
  Stream<GeoPoint> track();
}

/// Location tracking stopped because the device can no longer supply fixes.
class LocationUnavailable implements Exception {
  const LocationUnavailable(this.problem);
  final LocationProblem problem;
}
