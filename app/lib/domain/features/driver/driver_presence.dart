import 'dart:async';

import 'package:motoya/domain/features/passenger/map_markers.dart';
import 'package:motoya/domain/features/places/place.dart';

/// Where online drivers are and which way they go, so passengers see the
/// motorbikes near them facing along their streets.
/// With Firebase each driver writes their point to Firestore with a
/// geohash (section 8), and passengers read only free drivers around
/// their pickup, never who they are.
/// This phone's own driver among the online ones. Firestore files it
/// under the signed-in uid instead.
const ownDriverKey = 'me';

abstract interface class DriverPresenceService {
  /// The driver is online at [at]; called again on every new position.
  void publish(String driverId, GeoPoint at);

  /// The driver went offline or took a trip.
  void remove(String driverId);

  List<MapMotorbike> get current;
  Stream<List<MapMotorbike>> watch();
}
