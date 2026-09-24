import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../fare/fare_rules.dart';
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
  });

  final Place pickup;
  final Place? destination;
  final RouteResult? route;
  final bool loadingRoute;
  final double? offer;
  final PaymentMethod payment;
  final List<GeoPoint> nearbyDrivers;
  final DateTime now;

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
    if (request != _routeRequest) return;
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
