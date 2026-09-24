import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../fare/fare_rules.dart';
import '../onboarding/onboarding_controller.dart';
import '../places/current_place.dart';
import '../places/geocoding_service.dart';
import '../places/location_service.dart';
import '../places/place.dart';
import '../places/routing_service.dart';

enum PaymentMethod { cash, yape, plin }

extension PaymentMethodLabel on PaymentMethod {
  String get label => switch (this) {
    PaymentMethod.cash => 'Efectivo',
    PaymentMethod.yape => 'Yape',
    PaymentMethod.plin => 'Plin',
  };
}

/// Someone else who rides when the passenger asks for them (RN-65).
class OtherRider {
  const OtherRider({required this.name, required this.phone});

  final String name;

  /// Nine-digit Peruvian mobile, without +51.
  final String phone;

  String get firstName => name.split(' ').first;
}

/// Why the rider's data cannot be used, or null when it can.
String? validateRider(String rawName, String rawPhone, {String? ownPhone}) {
  final name = rawName.trim();
  final phone = rawPhone.replaceAll(RegExp(r'\D'), '');
  if (name.length < 2 || name.length > 30) {
    return 'Escribe su nombre (2 a 30 letras)';
  }
  if (!isValidPeruMobile(phone)) {
    return 'Escribe un celular de 9 dígitos que empiece con 9';
  }
  if (phone == ownPhone) return 'Ese es tu número; escribe el de quien viaja';
  return null;
}

/// Radius of the first search round (RN-05).
const searchRadiusKm = 1.5;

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
    this.showMyLocation = false,
    this.rider,
    this.preferFemale = false,
  });

  final Place pickup;
  final Place? destination;
  final RouteResult? route;
  final bool loadingRoute;
  final double? offer;
  final PaymentMethod payment;
  final List<GeoPoint> nearbyDrivers;
  final DateTime now;

  /// The location permission is granted, so the map shows the blue dot.
  final bool showMyLocation;

  /// Set when the ride is for someone else (RF-P28).
  final OtherRider? rider;

  /// "Prefiero conductora" (RF-P27, RN-64). Kept in the profile later
  /// (usuario.prefiere_conductora).
  final bool preferFemale;

  double? get recommended =>
      route == null ? null : FareRules.recommended(route!.distanceKm, now);
  bool get isNight => FareRules.isNight(now);
  bool get canSearch => route != null && offer != null && !loadingRoute;

  PassengerHomeState copyWith({
    Place? pickup,
    Place? destination,
    RouteResult? route,
    bool clearRoute = false,
    bool? loadingRoute,
    double? offer,
    bool clearOffer = false,
    PaymentMethod? payment,
    List<GeoPoint>? nearbyDrivers,
    bool? showMyLocation,
    OtherRider? rider,
    bool clearRider = false,
    bool? preferFemale,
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
      showMyLocation: showMyLocation ?? this.showMyLocation,
      rider: clearRider ? null : rider ?? this.rider,
      preferFemale: preferFemale ?? this.preferFemale,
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

  bool _locatedOnStart = false;

  /// CU-02 step 1: on opening, the pickup starts at the passenger's GPS
  /// position. Silent on failure; the Plaza Mayor stays as the pickup and
  /// the place list offers "Usar mi ubicación".
  Future<void> locateOnStart() async {
    if (_locatedOnStart) return;
    _locatedOnStart = true;
    final defaultPickup = state.pickup;
    try {
      final found = await locateCurrentPlace(
        ref.read(locationServiceProvider),
        ref.read(geocodingServiceProvider),
      );
      if (!ref.mounted) return;
      if (found.point != null) state = state.copyWith(showMyLocation: true);
      final place = found.place;
      // The passenger may have chosen a pickup while the GPS answered.
      if (place != null && identical(state.pickup, defaultPickup)) {
        await setPickup(place);
      }
    } on Exception {
      // No location plugin (tests) or no fix: keep the default pickup.
    }
  }

  void setRider(OtherRider? rider) => state = rider == null
      ? state.copyWith(clearRider: true)
      : state.copyWith(rider: rider);

  void setPreferFemale(bool value) =>
      state = state.copyWith(preferFemale: value);

  void locationGranted() => state = state.copyWith(showMyLocation: true);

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
    final bounds = FareRules.bounds(recommended);
    final next = ((offer + delta) * 10).round() / 10;
    if (next < bounds.min - 1e-9 || next > bounds.max + 1e-9) return;
    state = state.copyWith(offer: next);
  }

  /// A price the passenger typed by hand.
  void setOffer(double value) {
    final recommended = state.recommended;
    if (recommended == null) return;
    if (FareRules.offerError(value, recommended) != null) return;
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
    if (destination == null || destination.id == state.pickup.id) {
      state = state.copyWith(
        clearRoute: true,
        clearOffer: true,
        loadingRoute: false,
      );
      return;
    }
    state = state.copyWith(loadingRoute: true);
    final route = await ref
        .read(routingServiceProvider)
        .route(state.pickup.point, destination.point);
    if (!ref.mounted || request != _routeRequest) return;
    final withRoute = state.copyWith(route: route, loadingRoute: false);
    state = withRoute.copyWith(offer: withRoute.recommended);
  }

  /// Placeholder drivers until real locations come from Firestore.
  static List<GeoPoint> _fakeDriversAround(GeoPoint p) => [
    GeoPoint(p.lat + 0.004, p.lng - 0.003),
    GeoPoint(p.lat - 0.005, p.lng + 0.004),
    GeoPoint(p.lat + 0.002, p.lng + 0.008),
    GeoPoint(p.lat - 0.011, p.lng - 0.009),
  ];
}

final passengerHomeProvider =
    NotifierProvider<PassengerHomeController, PassengerHomeState>(
      PassengerHomeController.new,
    );
