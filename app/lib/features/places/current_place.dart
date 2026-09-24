import 'geocoding_service.dart';
import 'location_service.dart';
import 'place.dart';

/// The passenger's GPS position as a pickup [Place], or why it cannot be
/// used. [point] is set whenever the phone gave a position, even outside
/// the service area, so the map can still show it.
typedef CurrentPlace = ({
  Place? place,
  GeoPoint? point,
  String? error,
  LocationProblem? problem,
});

Future<CurrentPlace> locateCurrentPlace(
  LocationService location,
  GeocodingService geocoding,
) async {
  final result = await location.current();
  final point = result.point;
  if (point == null) {
    return (
      place: null,
      point: null,
      error: result.problem?.message,
      problem: result.problem,
    );
  }
  if (!inServiceArea(point)) {
    return (
      place: null,
      point: point,
      error: 'Tu ubicación está fuera de la zona de MotoYa',
      problem: null,
    );
  }
  final address = await geocoding.reverse(point);
  final unnamed = address.name == unnamedPointTitle;
  return (
    place: Place(
      address.id,
      unnamed ? 'Tu ubicación' : address.name,
      unnamed ? address.detail : 'Tu ubicación · ${address.detail}',
      point,
    ),
    point: point,
    error: null,
    problem: null,
  );
}
