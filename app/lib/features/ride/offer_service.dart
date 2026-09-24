import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'driver_summary.dart';

class RideRequest {
  const RideRequest({
    required this.recommended,
    required this.offer,
    this.femaleFirst = false,
  });

  final double recommended;
  final double offer;

  /// Only female drivers get it until [OfferService.openToAll] (RN-64).
  final bool femaleFirst;
}

class DriverOffer {
  const DriverOffer({
    required this.driver,
    required this.price,
    required this.etaMinutes,
  });

  final DriverSummary driver;
  final double price;
  final int etaMinutes;
}

/// Sends a ride request to nearby drivers and streams their answers
/// (RN-05 to RN-09). An answer for a driver replaces their previous one.
///
/// [FakeOfferService] simulates drivers until the Firestore implementation
/// exists; swap [offerServiceProvider] then.
abstract interface class OfferService {
  Stream<DriverOffer> request(RideRequest request);

  /// The passenger raised or lowered the offer and sent it again (RN-07).
  void updatePassengerOffer(double offer);

  /// No female driver answered in time: the request goes to everyone
  /// (RN-64).
  void openToAll();

  /// Stops the request; [reason] when the passenger cancels it (RF-P12).
  void cancel({String? reason});
}

/// A simulated driver: who, how much above the recommendation they want,
/// and minutes to the pickup.
typedef FakeDriver = (DriverSummary, double, int);

class FakeOfferService implements OfferService {
  FakeOfferService({this.speed = 1, this.drivers = defaultDrivers});

  /// Lets tests run the simulation faster.
  final double speed;
  final List<FakeDriver> drivers;

  static const defaultDrivers = <FakeDriver>[
    (
      DriverSummary(
        id: 'd1',
        name: 'Edwin Huamaní',
        rank: DriverRank.gold,
        rating: 4.8,
        trips: 1210,
        motorbike: 'Yamaha FZ 2.0',
        color: 'Azul',
        plate: '1395-8B',
      ),
      0.95,
      4,
    ),
    (
      DriverSummary(
        id: 'd2',
        name: 'Rosa Quispe',
        rank: DriverRank.silver,
        rating: 4.8,
        trips: 430,
        motorbike: 'Bajaj Pulsar NS200',
        color: 'Negra',
        plate: '7702-5A',
        female: true,
      ),
      1.10,
      3,
    ),
    (
      DriverSummary(
        id: 'd3',
        name: 'Wilber Ccente',
        rank: DriverRank.gold,
        rating: 4.9,
        trips: 812,
        motorbike: 'Honda CB190R',
        color: 'Roja',
        plate: '4821-3W',
      ),
      1.00,
      5,
    ),
    (
      DriverSummary(
        id: 'd4',
        name: 'Jhon Palomino',
        rank: DriverRank.newcomer,
        rating: 4.6,
        trips: 12,
        motorbike: 'Ronco Leopard 150',
        color: 'Plateada',
        plate: '6618-1D',
      ),
      1.25,
      6,
    ),
  ];

  final _timers = <Timer>[];
  final _answered = <String, (DriverSummary, double, int)>{};
  StreamController<DriverOffer>? _controller;
  RideRequest? _request;
  double _offer = 0;

  /// Each simulated driver wants at least this much.
  double _wantedBy(double factor) => _request!.recommended * factor - 0.2;

  /// A driver accepts the passenger's offer or counters it in steps of
  /// S/ 0.50 above it (RN-06).
  double _priceFor(double factor) {
    final missing = _wantedBy(factor) - _offer;
    if (missing <= 0) return _offer;
    return ((_offer + (missing * 2).ceil() / 2) * 10).round() / 10;
  }

  @override
  Stream<DriverOffer> request(RideRequest request) {
    cancel();
    _request = request;
    _offer = request.offer;
    _controller = StreamController<DriverOffer>();
    final first = request.femaleFirst
        ? drivers.where((d) => d.$1.female).toList()
        : drivers;
    _waiting = drivers.where((d) => !first.contains(d)).toList();
    _answerLater(first);
    return _controller!.stream;
  }

  /// Drivers who have not received the request yet (RN-64).
  List<FakeDriver> _waiting = const [];

  void _answerLater(List<FakeDriver> group) {
    final controller = _controller!;
    for (final (i, (driver, factor, eta)) in group.indexed) {
      _timers.add(
        Timer(Duration(milliseconds: ((1500 + i * 1700) / speed).round()), () {
          if (controller.isClosed) return;
          final price = _priceFor(factor);
          _answered[driver.id] = (driver, factor, eta);
          controller.add(
            DriverOffer(driver: driver, price: price, etaMinutes: eta),
          );
        }),
      );
    }
  }

  @override
  void openToAll() {
    final controller = _controller;
    if (controller == null || controller.isClosed) return;
    final waiting = _waiting;
    _waiting = const [];
    _answerLater(waiting);
  }

  @override
  void updatePassengerOffer(double offer) {
    _offer = offer;
    final controller = _controller;
    if (controller == null || controller.isClosed) return;
    // Drivers who asked for less than the new offer now accept it.
    for (final (driver, factor, eta) in _answered.values) {
      if (_offer >= _wantedBy(factor)) {
        controller.add(
          DriverOffer(driver: driver, price: _offer, etaMinutes: eta),
        );
      }
    }
  }

  @override
  void cancel({String? reason}) {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    _answered.clear();
    _waiting = const [];
    _controller?.close();
    _controller = null;
  }
}

final offerServiceProvider = Provider<OfferService>((ref) {
  final service = FakeOfferService();
  ref.onDispose(service.cancel);
  return service;
});
