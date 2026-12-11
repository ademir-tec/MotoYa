import 'dart:async';

import 'package:motoya/domain/features/driver/driver_request_service.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/place.dart';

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
  final _pending = <Completer<DriverAnswer>>[];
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
  Future<DriverAnswer> answer(
    IncomingRequest request,
    double price, {
    GeoPoint? position,
  }) {
    // The request stays reserved while the passenger decides.
    _expiry.remove(request.id)?.cancel();
    final completer = Completer<DriverAnswer>();
    _pending.add(completer);
    // Passengers take the price they asked for; a small counter-offer
    // usually wins too, a big one loses to another driver.
    final outcome = price - request.offer <= 1.0 + 1e-9
        ? AnswerOutcome.chosen
        : AnswerOutcome.choseAnother;
    _timers.add(
      Timer(_scaled(3000), () {
        _pending.remove(completer);
        if (!completer.isCompleted) completer.complete(DriverAnswer(outcome));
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
      if (!c.isCompleted) {
        c.complete(const DriverAnswer(AnswerOutcome.expired));
      }
    }
    _pending.clear();
    _controller?.close();
    _controller = null;
  }
}
