import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/places/geocoding_service.dart';
import 'package:motoya/composition/features/places/location_service.dart';
import 'package:motoya/composition/features/places/routing_service.dart';
import 'package:motoya/composition/runtime.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/passenger/map_markers.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/current_place.dart';
import 'package:motoya/domain/features/places/geocoding_service.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';

class PassengerHomeState {
  const PassengerHomeState({
    required this.pickup,

    this.destination,

    this.route,

    this.loadingRoute = false,

    this.offer,

    this.payment = PaymentMethod.cash,

    required this.nearbyDrivers,

    required this.now,

    this.rider,
    this.routeFailure,
  });

  final Place pickup;

  final Place? destination;

  final RouteResult? route;

  final bool loadingRoute;

  final double? offer;

  final PaymentMethod payment;

  final List<MapMotorbike> nearbyDrivers;

  final DateTime now;

  /// Set when the ride is for someone else (RF-P28).

  final OtherRider? rider;
  final String? routeFailure;

  double? get recommended => route == null
      ? null
      : route!.quote?.recommended ??
            FareRules.recommended(route!.distanceKm, now);

  ({double min, double max})? get offerBounds => recommended == null
      ? null
      : route?.quote == null
      ? FareRules.bounds(recommended!)
      : (min: route!.quote!.min, max: route!.quote!.max);

  bool get isNight => FareRules.isNight(now);

  bool get canSearch =>
      route != null && offer != null && !loadingRoute && !locatingPickup;

  /// The pickup is the GPS point and its street has not arrived yet; the

  /// driver must read an address, so the search waits for it.

  bool get locatingPickup => pickup.id == gpsPinId;

  /// The destination is where the passenger already is.

  bool get tooClose =>
      destination != null &&
      pickup.point.distanceKmTo(destination!.point) < minTripKm;

  PassengerHomeState copyWith({
    Place? pickup,

    Place? destination,

    RouteResult? route,

    bool clearRoute = false,

    bool? loadingRoute,

    double? offer,

    bool clearOffer = false,

    PaymentMethod? payment,

    List<MapMotorbike>? nearbyDrivers,

    OtherRider? rider,

    bool clearRider = false,
    String? routeFailure,
    bool clearRouteFailure = false,
  }) {
    return PassengerHomeState(
      pickup: pickup ?? this.pickup,

      destination: destination ?? this.destination,

      route: clearRoute ? null : route ?? this.route,

      loadingRoute: loadingRoute ?? this.loadingRoute,

      offer: clearOffer ? null : offer ?? this.offer,

      payment: payment ?? this.payment,

      nearbyDrivers: nearbyDrivers ?? this.nearbyDrivers,

      now: now,

      rider: clearRider ? null : rider ?? this.rider,
      routeFailure: clearRouteFailure
          ? null
          : routeFailure ?? this.routeFailure,
    );
  }
}

class PassengerHomeController extends Notifier<PassengerHomeState> {
  @override
  PassengerHomeState build() {
    final pickup = huamangaPlaces.first;

    return PassengerHomeState(
      pickup: pickup,

      nearbyDrivers: _fakeDriversAround(pickup.point),

      now: DateTime.now(),
    );
  }

  Future<void>? _firstPin;

  /// The pickup the GPS put there, while the passenger keeps it.

  Place? _gpsPickup;

  bool get _pickupUntouched =>
      identical(state.pickup, huamangaPlaces.first) ||
      identical(state.pickup, _gpsPickup);

  /// CU-02 step 1: on opening, the pickup starts at the passenger's

  /// position. Silent on failure; the Plaza Mayor stays as the pickup and

  /// the place list offers "Usar mi ubicación".

  ///

  /// The phone's last known position gives a pin at once; the fresh fix

  /// follows and moves it only if it is 30 m off; the street name arrives

  /// last. The returned future ends with the first pin (or with nothing to

  /// place), so the opening screen never waits for the slow part.

  Future<void> locateOnStart() => _firstPin ??= _locate();

  Future<void> _locate() {
    final firstPin = Completer<void>();

    void placed() {
      if (!firstPin.isCompleted) firstPin.complete();
    }

    unawaited(() async {
      final location = ref.read(locationServiceProvider);

      try {
        final last = await location.lastKnown();

        if (last != null && _placeGpsPin(last)) placed();

        final fresh = (await location.current()).point;

        final pin = _gpsPickup;

        final close =
            pin != null &&
            fresh != null &&
            pin.point.distanceKmTo(fresh) <= 0.03;

        if (fresh != null && !close) _placeGpsPin(fresh);
      } on Exception {
        // No location plugin (tests) or no fix: keep the default pickup.
      }

      placed();
    }());

    return firstPin.future;
  }

  /// Puts the pickup at the phone's [point] unless the passenger already

  /// chose one; the street name follows. True when placed.

  bool _placeGpsPin(GeoPoint point) {
    if (!ref.mounted || !inServiceArea(point) || !_pickupUntouched) {
      return false;
    }

    final gps = Place(gpsPinId, 'Buscando tu dirección…', '', point);

    _gpsPickup = gps;

    unawaited(setPickup(gps));

    unawaited(_nameGpsPickup(gps));

    return true;
  }

  /// The GPS point becomes its street, unless the pickup changed meanwhile.

  Future<void> _nameGpsPickup(Place gps) async {
    Place named;

    try {
      named = gpsPlace(
        await ref.read(geocodingServiceProvider).reverse(gps.point),
      );
    } on Object {
      named = gpsPlace(placeNear(gps.point));
    }

    if (!ref.mounted || !identical(state.pickup, gps)) return;

    _gpsPickup = named;

    state = state.copyWith(pickup: named);
  }

  void setRider(OtherRider? rider) => state = rider == null
      ? state.copyWith(clearRider: true)
      : state.copyWith(rider: rider);

  Future<void> setPickup(Place place) async {
    state = state.copyWith(
      pickup: place,

      nearbyDrivers: _fakeDriversAround(place.point),
    );

    await _updateRoute();
  }

  Future<void> setDestination(Place place) async {
    state = state.copyWith(destination: place);

    await _updateRoute();
  }

  void changeOffer(double delta) {
    final recommended = state.recommended;

    final offer = state.offer;

    if (recommended == null || offer == null) return;

    final bounds = state.offerBounds!;

    final next = ((offer + delta) * 10).round() / 10;

    if (next < bounds.min - 1e-9 || next > bounds.max + 1e-9) return;

    state = state.copyWith(offer: next);
  }

  /// A price the passenger typed by hand.

  void setOffer(double value) {
    final recommended = state.recommended;

    if (recommended == null) return;

    final bounds = state.offerBounds!;
    if (!value.isFinite || value < bounds.min || value > bounds.max) return;

    state = state.copyWith(offer: value);
  }

  void setPayment(PaymentMethod method) =>
      state = state.copyWith(payment: method);

  /// Increases with every route request, so a slow answer for an old

  /// destination cannot replace the current one.

  int _routeRequest = 0;

  Future<void> _updateRoute() async {
    final request = ++_routeRequest;

    final destination = state.destination;

    if (destination == null ||
        destination.id == state.pickup.id ||
        state.tooClose) {
      state = state.copyWith(
        clearRoute: true,

        clearOffer: true,

        loadingRoute: false,
      );

      return;
    }

    state = state.copyWith(
      loadingRoute: true,
      clearRoute: true,
      clearOffer: true,
      clearRouteFailure: true,
    );

    RouteResult route;
    try {
      route = await ref
          .read(passengerRoutingServiceProvider)
          .route(state.pickup.point, destination.point);
    } on Object {
      if (ref.mounted && request == _routeRequest) {
        state = state.copyWith(
          loadingRoute: false,
          clearRoute: true,
          clearOffer: true,
          routeFailure: 'No se pudo obtener la tarifa. Selecciona nuevamente tu destino para reintentar.',
        );
      }
      return;
    }

    if (!ref.mounted || request != _routeRequest) return;

    final withRoute = state.copyWith(route: route, loadingRoute: false);

    state = withRoute.copyWith(offer: withRoute.recommended);
  }

  /// Placeholder drivers until real locations come from Firestore.

  /// Simulated motorbikes, each facing along its street. None when the

  /// real drivers online come from the server.

  static List<MapMotorbike> _fakeDriversAround(GeoPoint p) => liveServerEnabled
      ? const []
      : [
          MapMotorbike(GeoPoint(p.lat + 0.004, p.lng - 0.003), heading: 20),

          MapMotorbike(GeoPoint(p.lat - 0.005, p.lng + 0.004), heading: 110),

          MapMotorbike(GeoPoint(p.lat + 0.002, p.lng + 0.008), heading: 200),

          MapMotorbike(GeoPoint(p.lat - 0.011, p.lng - 0.009), heading: 290),
        ];
}
