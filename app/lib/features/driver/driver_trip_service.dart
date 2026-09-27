import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../fare/fare_rules.dart';
import '../places/place.dart';
import '../places/routing_service.dart';
import '../trip/trip_service.dart' show ChatAuthor, ChatMessage;
import 'driver_request_service.dart';
import 'wallet.dart';

/// RN-62: after this many wrong PINs, support is told.
const maxPinTries = 3;

/// A ride the passenger gave to this driver.
class DriverTripStart {
  const DriverTripStart({required this.request, required this.price});

  final IncomingRequest request;

  /// The agreed price; fixed from now on (RN-10).
  final double price;
}

sealed class PinResult {
  const PinResult();
}

final class PinAccepted extends PinResult {
  const PinAccepted();
}

final class PinWrong extends PinResult {
  const PinWrong(this.triesLeft);

  final int triesLeft;
}

/// Three wrong tries: support is told and the driver waits for them
/// (RN-62).
final class PinLocked extends PinResult {
  const PinLocked();
}

/// What the driver collects and what MotoYa deducts, as the server
/// computed them (RN-11, RN-30, RN-33).
class TripClosing {
  const TripClosing({
    required this.total,
    required this.surcharge,
    required this.commission,
    required this.commissionWaived,
  });

  final double total;
  final double surcharge;

  /// Deducted from the balance; zero in the launch month.
  final double commission;

  /// In the launch month, what the commission would have been (RN-30);
  /// zero otherwise.
  final double commissionWaived;
}

/// What the server tells the driver's app during a trip.
sealed class DriverTripEvent {
  const DriverTripEvent();
}

final class PassengerMessage extends DriverTripEvent {
  const PassengerMessage(this.message);

  final ChatMessage message;
}

final class WaitTick extends DriverTripEvent {
  const WaitTick(this.waited, this.surcharge);

  final Duration waited;
  final double surcharge;
}

/// The driver's side of an assigned trip (RF-C13, RF-C18, RF-C21).
/// Money always comes from the server; the app never computes what is
/// charged.
abstract interface class DriverTripService {
  Stream<DriverTripEvent> open(DriverTripStart trip);

  /// "Llegué". The server checks the 100 m (RN-31).
  Future<bool> markArrived(GeoPoint position);

  Future<PinResult> checkPin(String pin);

  Future<TripClosing> finishTrip();

  /// "Pasajero no se presentó" after [WaitRules.noShowAfter]. The server gives the
  /// passenger a warning, or suspends them the third time (RN-35).
  ///
  /// False when the server does not see the driver within
  /// [WaitRules.noShowWithinMeters] of the pickup.
  Future<bool> noShow(GeoPoint position);

  Future<void> cancel(String reason);

  void sendMessage(String text);

  void ratePassenger(int stars);

  void close();
}

/// The phone's position during a trip. Real phones stream the GPS;
/// [SimulatedDrive] moves along the planned path for demos and tests.
abstract interface class DriverPositionFeed {
  Stream<GeoPoint> follow(List<GeoPoint> path);
}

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

class FakeDriverTripService implements DriverTripService {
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
  Future<PinResult> checkPin(String pin) async {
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
  Future<TripClosing> finishTrip() async {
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

final driverTripServiceProvider = Provider<DriverTripService>((ref) {
  final wallet = ref.read(walletServiceProvider);
  final service = FakeDriverTripService(
    wallet: wallet is FakeWalletService ? wallet : null,
  );
  ref.onDispose(service.close);
  return service;
});

final driverPositionFeedProvider = Provider<DriverPositionFeed>(
  (ref) => SimulatedDrive(),
);
