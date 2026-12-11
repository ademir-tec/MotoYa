import 'package:motoya/domain/features/places/geocoding_service.dart';
import 'package:motoya/domain/features/places/location_service.dart';
import 'package:motoya/domain/features/places/place.dart';

/// The passenger's GPS position as a pickup [Place], or why it cannot be
/// used. [point] is set whenever the phone gave a position, even outside
/// the service area, so the map can still show it.
typedef CurrentPlace = ({
  Place? place,
  GeoPoint? point,
  String? error,
  LocationProblem? problem,
});

/// Id of the pickup pin the GPS just placed, while its street is looked up.
const gpsPinId = 'gps';

/// The passenger's own position named by its street, never "Tu ubicación"
/// (the owner, 29 Sep 2026): the driver has to read where to go. With no
/// street, the distance to the closest well-known place.
Place gpsPlace(Place address) {
  if (address.name != unnamedPointTitle) return address;
  final near = placeNear(address.point).detail;
  return Place(
    address.id,
    near,
    address.detail == near ? '' : address.detail,
    address.point,
  );
}
