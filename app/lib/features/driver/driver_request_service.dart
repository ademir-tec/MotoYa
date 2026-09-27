import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../passenger/passenger_home_controller.dart';
import '../places/place.dart';
import '../ride/driver_summary.dart';

/// A passenger's request as a nearby driver sees it (RF-C07).
class IncomingRequest {
  const IncomingRequest({
    required this.id,
    required this.passengerName,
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
  final String passengerName;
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

/// What reaches an online driver: new requests, and requests that are no
/// longer open (another driver won, the passenger cancelled, or nobody
/// answered in [requestLifetime]).
sealed class RequestEvent {
  const RequestEvent();
}

final class RequestArrived extends RequestEvent {
  const RequestArrived(this.request);

  final IncomingRequest request;
}

final class RequestWithdrawn extends RequestEvent {
  const RequestWithdrawn(this.id);

  final String id;
}

/// A request disappears from the driver's list after this (CU-03, 3a).
const requestLifetime = Duration(seconds: 45);

/// The driver's side of the negotiation (RF-C06 to RF-C08). Several
/// requests can be open at once, so none is lost while the driver reads
/// another.
///
/// [FakeDriverRequestService] invents passengers until Firestore and
/// Cloud Functions exist; swap [driverRequestServiceProvider] then.
abstract interface class DriverRequestService {
  /// Requests near the driver while they are online.
  Stream<RequestEvent> goOnline(GeoPoint position);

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
  FakeDriverRequestService({this.speed = 1});

  /// Lets tests run the simulation faster.
  final double speed;

  /// At most this many requests open at once in the simulation.
  static const maxOpen = 4;

  static final _templates = [
    _template('r1', 'Ana', 4.9, 0, 2, 3.2, 12, 7.70, PaymentMethod.yape, 0.3),
    _template('r2', 'Carlos', 4.6, 1, 4, 2.1, 8, 5.00, PaymentMethod.cash, 0.9),
    _template('r3', 'Lucía', 4.8, 9, 7, 2.6, 10, 6.00, PaymentMethod.plin, 1.1),
    _template('r4', 'Jorge', 4.7, 8, 3, 3.8, 14, 8.50, PaymentMethod.cash, 0.6),
  ];

  static IncomingRequest _template(
    String id,
    String name,
    double rating,
    int from,
    int to,
    double km,
    int minutes,
    double offer,
    PaymentMethod payment,
    double kmToPickup,
  ) {
    final a = huamangaPlaces[from];
    final b = huamangaPlaces[to];
    return IncomingRequest(
      id: id,
      passengerName: name,
      passengerRating: rating,
      pickupName: a.name,
      destinationName: b.name,
      pickup: a.point,
      destination: b.point,
      route: [a.point, b.point],
      distanceKm: km,
      minutes: minutes,
      offer: offer,
      payment: payment,
      kmToPickup: kmToPickup,
      minutesToPickup: (kmToPickup * 4).ceil(),
    );
  }

  StreamController<RequestEvent>? _controller;
  final _timers = <Timer>[];
  final _expiry = <String, Timer>{};
  final _pending = <Completer<AnswerOutcome>>[];
  int _sent = 0;

  Duration _scaled(int ms) => Duration(milliseconds: (ms / speed).round());

  @override
  Stream<RequestEvent> goOnline(GeoPoint position) {
    goOffline();
    _controller = StreamController<RequestEvent>();
    // A first request soon, then a new one now and then.
    _timers.add(Timer(_scaled(2000), _arrive));
    _timers.add(Timer(_scaled(5000), _arrive));
    _timers.add(Timer.periodic(_scaled(12000), (_) => _arrive()));
    return _controller!.stream;
  }

  void _emit(RequestEvent event) {
    final controller = _controller;
    if (controller != null && !controller.isClosed) controller.add(event);
  }

  void _arrive() {
    if (_expiry.length >= maxOpen) return;
    final t = _templates[_sent % _templates.length];
    _sent++;
    final request = IncomingRequest(
      id: '${t.id}-$_sent',
      passengerName: t.passengerName,
      passengerRating: t.passengerRating,
      pickupName: t.pickupName,
      destinationName: t.destinationName,
      pickup: t.pickup,
      destination: t.destination,
      route: t.route,
      distanceKm: t.distanceKm,
      minutes: t.minutes,
      offer: t.offer,
      payment: t.payment,
      kmToPickup: t.kmToPickup,
      minutesToPickup: t.minutesToPickup,
    );
    _expiry[request.id] = Timer(
      _scaled(requestLifetime.inMilliseconds),
      () => _withdraw(request.id),
    );
    _emit(RequestArrived(request));
  }

  void _withdraw(String id) {
    _expiry.remove(id)?.cancel();
    _emit(RequestWithdrawn(id));
  }

  @override
  Future<AnswerOutcome> answer(IncomingRequest request, double price) {
    // The request stays reserved while the passenger decides.
    _expiry.remove(request.id)?.cancel();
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
      }),
    );
    return completer.future;
  }

  @override
  void skip(IncomingRequest request) => _expiry.remove(request.id)?.cancel();

  @override
  void goOffline() {
    for (final t in [..._timers, ..._expiry.values]) {
      t.cancel();
    }
    _timers.clear();
    _expiry.clear();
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
  final service = FakeDriverRequestService();
  ref.onDispose(service.goOffline);
  return service;
});
