import 'dart:async';

import 'package:motoya/domain/features/driver/driver_presence.dart';
import 'package:motoya/domain/features/passenger/map_markers.dart';
import 'package:motoya/domain/features/places/place.dart';

/// Keeps the online drivers of this phone in memory until Firestore is

/// connected: switching to passenger mode shows your own motorbike.

class LocalDriverPresence implements DriverPresenceService {
  final _drivers = <String, MapMotorbike>{};

  final _headings = <String, HeadingTracker>{};

  final _changes = StreamController<List<MapMotorbike>>.broadcast();

  @override
  List<MapMotorbike> get current => List.unmodifiable(_drivers.values);

  @override
  Stream<List<MapMotorbike>> watch() => _changes.stream;

  @override
  void publish(String driverId, GeoPoint at) {
    final heading = _headings.putIfAbsent(driverId, HeadingTracker.new);

    _drivers[driverId] = MapMotorbike(at, heading: heading.update(at));

    _emit();
  }

  @override
  void remove(String driverId) {
    _headings.remove(driverId);

    if (_drivers.remove(driverId) != null) _emit();
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(current);
  }

  void dispose() => _changes.close();
}
