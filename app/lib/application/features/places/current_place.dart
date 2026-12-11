import 'package:motoya/domain/features/places/current_place.dart';
import 'package:motoya/domain/features/places/geocoding_service.dart';
import 'package:motoya/domain/features/places/location_service.dart';
import 'package:motoya/domain/features/places/place.dart';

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
      error: 'Estás fuera de Huamanga: $outsideServiceArea',
      problem: null,
    );
  }
  return (
    place: gpsPlace(await geocoding.reverse(point)),
    point: point,
    error: null,
    problem: null,
  );
}
