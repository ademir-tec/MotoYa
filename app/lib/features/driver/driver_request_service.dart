import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../passenger/passenger_home_controller.dart';
import '../places/place.dart';
import '../places/routing_service.dart';
import '../ride/driver_summary.dart';

/// A passenger's request as a nearby driver sees it (RF-C07).
class IncomingRequest {
  const IncomingRequest({
    required this.id,
    required this.passengerAlias,
    required this.passengerRating,
    required this.pickupName,
    required this.destinationName,
    required this.pickup,
    required this.destination,
    required this.route,
    required this.distanceKm,
    required this.minutes,
    required this.offer,
    required this.payment,
    required this.kmToPickup,
    required this.minutesToPickup,
  });

  final String id;
  final String passengerAlias;
  final double passengerRating;
  final String pickupName;
  final String destinationName;
  final GeoPoint pickup;
  final GeoPoint destination;
  final List<GeoPoint> route;
  final double distanceKm;
  final int minutes;
  final double offer;
  final PaymentMethod payment;
  final double kmToPickup;
  final int minutesToPickup;
}

/// What the passenger did with the driver's answer.
enum AnswerOutcome { chosen, choseAnother, expired }

/// The driver's side of the negotiation (RF-C06 to RF-C08).
///
/// [FakeDriverRequestService] invents passengers until Firestore and
/// Cloud Functions exist; swap [driverRequestServiceProvider] then.
abstract interface class DriverRequestService {
  /// Requests near the driver while they are online.
  Stream<IncomingRequest> goOnline(GeoPoint position);

  void goOffline();

  /// Accepts the offer (price == offer) or counters it (RN-06). Completes
  /// when the passenger decides or the answer expires (RN-08).
  Future<AnswerOutcome> answer(IncomingRequest request, double price);

  /// The driver let this request go.
  void skip(IncomingRequest request);
}

/// The driver using the app; real data comes from their approved
/// registration (RF-C25).
const fakeMe = DriverSummary(
  id: 'me',
  name: 'Luis Gómez',
  rank: DriverRank.bronze,
  rating: 4.7,
  trips: 85,
  motorbike: 'Honda XR150L',
  color: 'Roja',
  plate: '5520-4C',
);

/// Where the simulated driver waits: two blocks from the Plaza Mayor.
const fakeDriverPosition = GeoPoint(-13.1590, -74.2244);

class FakeDriverRequestService implements DriverRequestService {
  FakeDriverRequestService({this.speed = 1, this.routing});

  /// Lets tests run the simulation faster.
  final double speed;

  /// Draws each request's route along streets; straight line when null.
  final RoutingService? routing;

  static final _requests = [
    IncomingRequest(
      id: 'r1',
      passengerAlias: 'Ana',
      passengerRating: 4.9,
      pickupName: huamangaPlaces[0].name,
      destinationName: huamangaPlaces[2].name,
      pickup: huamangaPlaces[0].point,
      destination: huamangaPlaces[2].point,
      route: [huamangaPlaces[0].point, huamangaPlaces[2].point],
      distanceKm: 3.2,
      minutes: 12,
      offer: 7.70,
      payment: PaymentMethod.yape,
      kmToPickup: 0.3,
      minutesToPickup: 2,
    ),
    IncomingRequest(
      id: 'r2',
      passengerAlias: 'Carlos',
      passengerRating: 4.6,
      pickupName: huamangaPlaces[1].name,
      destinationName: huamangaPlaces[3].name,
      pickup: huamangaPlaces[1].point,
      destination: huamangaPlaces[3].point,
      route: [huamangaPlaces[1].point, huamangaPlaces[3].point],
      distanceKm: 2.1,
      minutes: 8,
      offer: 5.00,
      payment: PaymentMethod.cash,
      kmToPickup: 0.9,
      minutesToPickup: 4,
    ),
  ];

  StreamController<IncomingRequest>? _controller;
  final _timers = <Timer>[];
  final _pending = <Completer<AnswerOutcome>>[];
  int _next = 0;

  Duration _scaled(int ms) => Duration(milliseconds: (ms / speed).round());

  @override
  Stream<IncomingRequest> goOnline(GeoPoint position) {
    goOffline();
    _controller = StreamController<IncomingRequest>();
    _scheduleNext(4000);
    return _controller!.stream;
  }

  void _scheduleNext(int ms) {
    _timers.add(
      Timer(_scaled(ms), () async {
        final controller = _controller;
        if (controller == null || controller.isClosed) return;
        final request = await _withRoute(_requests[_next % _requests.length]);
        _next++;
        if (!controller.isClosed) controller.add(request);
      }),
    );
  }

  Future<IncomingRequest> _withRoute(IncomingRequest r) async {
    final routing = this.routing;
    if (routing == null) return r;
    try {
      final route = await routing.route(r.pickup, r.destination);
      return IncomingRequest(
        id: r.id,
        passengerAlias: r.passengerAlias,
        passengerRating: r.passengerRating,
        pickupName: r.pickupName,
        destinationName: r.destinationName,
        pickup: r.pickup,
        destination: r.destination,
        route: route.points,
        distanceKm: r.distanceKm,
        minutes: r.minutes,
        offer: r.offer,
        payment: r.payment,
        kmToPickup: r.kmToPickup,
        minutesToPickup: r.minutesToPickup,
      );
    } on Object {
      return r;
    }
  }

  @override
  Future<AnswerOutcome> answer(IncomingRequest request, double price) {
    final completer = Completer<AnswerOutcome>();
    _pending.add(completer);
    // Passengers take the price they asked for; a small counter-offer
    // usually wins too, a big one loses to another driver.
    final outcome = price - request.offer <= 1.0 + 1e-9
        ? AnswerOutcome.chosen
        : AnswerOutcome.choseAnother;
    _timers.add(
      Timer(_scaled(3000), () {
        _pending.remove(completer);
        if (!completer.isCompleted) completer.complete(outcome);
        if (outcome != AnswerOutcome.chosen) _scheduleNext(8000);
      }),
    );
    return completer.future;
  }

  @override
  void skip(IncomingRequest request) => _scheduleNext(8000);

  @override
  void goOffline() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    // Answers still waiting lose their request when the driver leaves.
    for (final c in _pending) {
      if (!c.isCompleted) c.complete(AnswerOutcome.expired);
    }
    _pending.clear();
    _controller?.close();
    _controller = null;
  }
}

final driverRequestServiceProvider = Provider<DriverRequestService>((ref) {
  final service = FakeDriverRequestService(
    routing: ref.read(routingServiceProvider),
  );
  ref.onDispose(service.goOffline);
  return service;
});
