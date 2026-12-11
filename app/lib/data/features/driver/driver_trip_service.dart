import 'package:motoya/domain/demo_controls.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:motoya/data/features/driver/wallet.dart';
import 'package:motoya/domain/features/driver/driver_trip_service.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/places/location_service.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';

class SimulatedDrive implements DriverPositionFeed {
  SimulatedDrive({
    this.timeScale = 10,

    this.tick = const Duration(milliseconds: 250),
  });

  /// Simulated seconds per real second.

  final double timeScale;

  final Duration tick;

  @override
  Stream<GeoPoint> follow(List<GeoPoint> path) {
    final controller = StreamController<GeoPoint>();

    final meters = [
      for (var i = 1; i < path.length; i++)
        path[i - 1].distanceKmTo(path[i]) * 1000,
    ].fold(0.0, (a, b) => a + b);

    final metersPerTick =
        averageMotoKmh / 3.6 * tick.inMicroseconds / 1e6 * timeScale;

    var done = 0.0;

    Timer? timer;

    controller
      ..onListen = () {
        controller.add(path.first);

        timer = Timer.periodic(tick, (_) {
          done = math.min(meters, done + metersPerTick);

          controller.add(pointAlong(path, meters == 0 ? 1 : done / meters));

          if (done >= meters) timer?.cancel();
        });
      }
      ..onCancel = () => timer?.cancel();

    return controller.stream;
  }
}

class FakeDriverTripService
    implements DriverTripService, DemoDriverTripControl {
  FakeDriverTripService({this.timeScale = 10, math.Random? random, this.wallet})
    : _random = random ?? math.Random();

  final double timeScale;

  /// Where the simulated server charges the commission.

  final FakeWalletService? wallet;

  final math.Random _random;

  static const _replies = {
    'En camino': 'Gracias, aquí espero',

    'Estoy cerca': 'Ok',

    'Ya llegué': 'Ya salgo',

    'Estoy afuera': 'Ya voy',
  };

  StreamController<DriverTripEvent>? _events;

  final _timers = <Timer>[];

  DriverTripStart? _trip;

  String _pin = '';

  int _wrongPins = 0;

  double _surcharge = 0;

  /// Development only: the PIN the simulated passenger would say.

  @override
  String get debugPin => _pin;

  @override
  Stream<DriverTripEvent> open(DriverTripStart trip) {
    close();

    _trip = trip;

    _pin = (1000 + _random.nextInt(9000)).toString();

    _wrongPins = 0;

    _surcharge = 0;

    _events = StreamController<DriverTripEvent>();

    return _events!.stream;
  }

  @override
  Future<bool> markArrived(GeoPoint position) async {
    final trip = _trip;

    if (trip == null) return false;

    if (position.distanceKmTo(trip.request.pickup) > 0.1) return false;

    var waited = 0.0;

    _timers.add(
      Timer.periodic(const Duration(seconds: 1), (t) {
        waited += timeScale;

        final d = Duration(seconds: waited.round());

        _surcharge = WaitRules.surcharge(d);

        _emit(WaitTick(d, _surcharge));
      }),
    );

    _say('Ya salgo', after: 3);

    return true;
  }

  @override
  Future<PinResult> checkPin(String pin, GeoPoint position) async {
    if (_wrongPins >= maxPinTries) return const PinLocked();

    if (pin == _pin) {
      _stopTimers();

      return const PinAccepted();
    }

    _wrongPins++;

    return _wrongPins >= maxPinTries
        ? const PinLocked()
        : PinWrong(maxPinTries - _wrongPins);
  }

  @override
  Future<TripClosing> finishTrip(GeoPoint position) async {
    final trip = _trip!;

    _stopTimers();

    final commission = DriverRules.commission(trip.request.distanceKm);

    // Without a wallet, the fake runs inside the launch month (RN-28).

    final wallet = this.wallet;

    final inLaunch =
        wallet == null || wallet.current.inLaunchAt(DateTime.now());

    if (!inLaunch) {
      wallet.chargeCommission(
        commission,

        'Viaje a ${trip.request.destinationName}',
      );
    }

    return TripClosing(
      total: trip.price + _surcharge,

      surcharge: _surcharge,

      commission: inLaunch ? 0 : commission,

      commissionWaived: inLaunch ? commission : 0,
    );
  }

  @override
  Future<bool> noShow(GeoPoint position) async {
    final trip = _trip;

    if (trip == null) return false;

    final meters = position.distanceKmTo(trip.request.pickup) * 1000;

    if (meters > WaitRules.noShowWithinMeters) return false;

    _stopTimers();

    return true;
  }

  @override
  Future<void> cancel(String reason) async => _stopTimers();

  @override
  void sendMessage(String text) => _say(_replies[text] ?? 'Ok', after: 2);

  @override
  void ratePassenger(int stars) {}

  @override
  void updatePosition(GeoPoint position) {}

  @override
  void publishRoute(List<GeoPoint> points, {required bool toPickup}) {}

  void _say(String text, {required int after}) => _timers.add(
    Timer(Duration(seconds: after), () {
      _emit(PassengerMessage(ChatMessage(ChatAuthor.passenger, text)));
    }),
  );

  void _emit(DriverTripEvent event) {
    final events = _events;

    if (events != null && !events.isClosed) events.add(event);
  }

  void _stopTimers() {
    for (final t in _timers) {
      t.cancel();
    }

    _timers.clear();
  }

  @override
  void close() {
    _stopTimers();

    _events?.close();

    _events = null;
  }
}

/// Follows the phone's GPS; the planned path only matters to simulations.

class GpsDrive implements DriverPositionFeed {
  GpsDrive(this._tracker);

  final LocationTracker _tracker;

  @override
  Stream<GeoPoint> follow(List<GeoPoint> path) => _tracker.track();
}
