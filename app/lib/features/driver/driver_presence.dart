import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../places/place.dart';

/// Where online drivers are, so passengers see the motorbikes near them.
/// With Firebase each driver writes their point to Firestore with a
/// geohash (section 8), and passengers read only free drivers around
/// their pickup, never who they are.
abstract interface class DriverPresenceService {
  /// The driver is online at [at]; called again on every new position.
  void publish(String driverId, GeoPoint at);

  /// The driver went offline or took a trip.
  void remove(String driverId);

  List<GeoPoint> get current;
  Stream<List<GeoPoint>> watch();
}

/// Keeps the online drivers of this phone in memory until Firestore is
/// connected: switching to passenger mode shows your own motorbike.
class LocalDriverPresence implements DriverPresenceService {
  final _drivers = <String, GeoPoint>{};
  final _changes = StreamController<List<GeoPoint>>.broadcast();

  @override
  List<GeoPoint> get current => List.unmodifiable(_drivers.values);

  @override
  Stream<List<GeoPoint>> watch() => _changes.stream;

  @override
  void publish(String driverId, GeoPoint at) {
    _drivers[driverId] = at;
    _emit();
  }

  @override
  void remove(String driverId) {
    if (_drivers.remove(driverId) != null) _emit();
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(current);
  }

  void dispose() => _changes.close();
}

final driverPresenceProvider = Provider<DriverPresenceService>((ref) {
  final presence = LocalDriverPresence();
  ref.onDispose(presence.dispose);
  return presence;
});

/// The online drivers' points, kept up to date.
class OnlineDriversController extends Notifier<List<GeoPoint>> {
  @override
  List<GeoPoint> build() {
    final presence = ref.watch(driverPresenceProvider);
    final subscription = presence.watch().listen((d) => state = d);
    ref.onDispose(subscription.cancel);
    return presence.current;
  }
}

final onlineDriversProvider =
    NotifierProvider<OnlineDriversController, List<GeoPoint>>(
      OnlineDriversController.new,
    );
