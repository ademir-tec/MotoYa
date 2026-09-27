import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../fare/fare_rules.dart';
import '../places/place.dart';
import '../places/routing_service.dart';
import '../ride/offer_service.dart';
import '../ride/ride_search_controller.dart';

/// Everything fixed when the passenger accepts an offer.
class TripStart {
  const TripStart({
    required this.draft,
    required this.offer,
    required this.pin,
  });

  final RideDraft draft;
  final DriverOffer offer;

  /// Four-digit code the driver types to start the trip (RN-62).
  final String pin;
}

enum ChatAuthor { passenger, driver, system }

class ChatMessage {
  const ChatMessage(this.author, this.text, {this.automatic = false});

  final ChatAuthor author;
  final String text;

  /// Sent by the app on the driver's behalf, such as "Ya llegué".
  final bool automatic;
}

/// What the server tells the passenger's app during a trip.
sealed class TripEvent {
  const TripEvent();
}

final class DriverMoved extends TripEvent {
  const DriverMoved(this.position, this.progress, this.minutesLeft);

  final GeoPoint position;

  /// 0 to 1 within the current leg (to the pickup, or to the destination).
  final double progress;
  final int minutesLeft;
}

/// The driver tapped "Llegué" at the pickup point.
final class DriverArrived extends TripEvent {
  const DriverArrived();
}

final class WaitUpdated extends TripEvent {
  const WaitUpdated(this.waited, this.surcharge);

  final Duration waited;
  final double surcharge;
}

/// The driver typed the right PIN.
final class TripStarted extends TripEvent {
  const TripStarted();
}

final class TripFinished extends TripEvent {
  const TripFinished(this.total);

  /// Agreed fare plus any waiting surcharge, as computed by the server.
  final double total;
}

/// The driver waited [WaitRules.noShowAfter] and cancelled.
final class DriverCancelledNoShow extends TripEvent {
  const DriverCancelledNoShow();
}

final class MessageReceived extends TripEvent {
  const MessageReceived(this.message);

  final ChatMessage message;
}

/// The motorbike stopped for 7 minutes or left the route by 500 m, so the
/// server asks "¿Todo bien?" (section 4.9).
final class SafetyCheckRequested extends TripEvent {
  const SafetyCheckRequested();
}

/// Follows one trip after the passenger accepted a driver.
///
/// [FakeTripService] simulates the driver until the Firestore and Cloud
/// Functions implementation exists; swap [tripServiceProvider] then. Money
/// (surcharges, penalties, totals) always comes from the server.
abstract interface class TripService {
  Stream<TripEvent> follow(TripStart trip);

  void sendMessage(String text);

  /// The passenger says they are on the motorbike; the driver still has to
  /// type the PIN.
  void notifyBoarded();

  void answerSafetyCheck({required bool fine});

  /// Alerts support with the live location, driver and route (RF-P15).
  void sendSos({required bool automatic});

  /// Cancels the trip with the passenger's [reason] (RF-P12). It never
  /// costs money (RN-34).
  void cancel({String? reason});

  void submitReview({required int stars, required String comment});
}

enum _Leg { toPickup, waiting, boarding, toDestination, done }

class FakeTripService implements TripService {
  FakeTripService({
    this.routing,
    this.timeScale = 10,
    this.tick = const Duration(milliseconds: 200),
  });

  /// Draws the driver's way to the pickup along streets; straight line
  /// when null.
  final RoutingService? routing;

  /// Simulated seconds per real second: at 10 the free wait lasts 30 s and
  /// the driver gives up after 60 s, enough time to try the screens.
  final double timeScale;
  final Duration tick;

  static const _replies = {
    'Ya salgo': 'Ok, aquí te espero',
    'Espérame 2 minutos': 'Está bien',
    'Estoy en la puerta': 'Ya te veo',
  };

  StreamController<TripEvent>? _events;
  Timer? _ticker;
  final _timers = <Timer>[];
  TripStart? _trip;
  var _leg = _Leg.done;
  late GeoPoint _driverStart;
  List<GeoPoint> _approach = const [];
  double _seconds = 0;
  double _surcharge = 0;
  bool _saidNear = false;
  bool _stopped = false;

  @override
  Stream<TripEvent> follow(TripStart trip) {
    cancel();
    _trip = trip;
    _leg = _Leg.toPickup;
    _seconds = 0;
    _surcharge = 0;
    _saidNear = false;
    _stopped = false;
    _driverStart = _startFor(trip);
    _approach = [_driverStart, trip.draft.pickup];
    routing?.route(_driverStart, trip.draft.pickup).then((route) {
      if (identical(_trip, trip)) _approach = route.points;
    }, onError: (_) {});
    final events = _events = StreamController<TripEvent>();
    _later(const Duration(milliseconds: 700), () => _say('En camino'));
    _ticker = Timer.periodic(tick, (_) => _onTick());
    return events.stream;
  }

  /// Puts the driver as far from the pickup as their ETA says, in a
  /// direction that depends on who they are.
  GeoPoint _startFor(TripStart trip) {
    final km =
        trip.offer.etaMinutes /
        60 *
        averageMotoKmh /
        EstimatedRoutingService.detourFactor;
    final bearing = trip.offer.driver.id.codeUnits.fold(0, (a, b) => a + b);
    return trip.draft.pickup.offsetKm(km, bearing.toDouble());
  }

  void _onTick() {
    final trip = _trip!;
    final step = tick.inMicroseconds / 1e6 * timeScale;
    switch (_leg) {
      case _Leg.toPickup:
        _seconds += step;
        final eta = trip.offer.etaMinutes;
        final f = math.min(1.0, _seconds / (eta * 60));
        _emit(
          DriverMoved(
            pointAlong(_approach, f),
            f,
            math.max(1, ((1 - f) * eta).ceil()),
          ),
        );
        if (f >= 0.6 && !_saidNear) {
          _saidNear = true;
          _say('Estoy cerca');
        }
        if (f >= 1) {
          _leg = _Leg.waiting;
          _seconds = 0;
          _emit(const DriverArrived());
          _say('Ya llegué', automatic: true);
        }
      case _Leg.waiting:
        _seconds += step;
        final waited = Duration(seconds: _seconds.floor());
        _surcharge = WaitRules.surcharge(waited);
        _emit(WaitUpdated(waited, _surcharge));
        // The simulated driver is patient: two minutes past the free
        // wait, so demos show the surcharge before the no-show.
        if (waited >= WaitRules.freeWait + const Duration(minutes: 2)) {
          _emit(const DriverCancelledNoShow());
          _finish();
        }
      case _Leg.toDestination:
        if (_stopped) return;
        _seconds += step;
        final minutes = trip.draft.minutes;
        final f = math.min(1.0, _seconds / (minutes * 60));
        _emit(
          DriverMoved(
            pointAlong(trip.draft.route, f),
            f,
            math.max(1, ((1 - f) * minutes).ceil()),
          ),
        );
        if (f >= 1) {
          _emit(TripFinished(trip.offer.price + _surcharge));
          _finish();
        }
      case _Leg.boarding:
      case _Leg.done:
        break;
    }
  }

  @override
  void sendMessage(String text) {
    if (_leg == _Leg.done) return;
    _later(
      const Duration(milliseconds: 1400),
      () => _say(_replies[text] ?? 'Ok'),
    );
  }

  @override
  void notifyBoarded() {
    if (_leg != _Leg.waiting) return;
    _leg = _Leg.boarding;
    // The driver types the PIN on their phone.
    _later(const Duration(milliseconds: 1500), () {
      _leg = _Leg.toDestination;
      _seconds = 0;
      _emit(const TripStarted());
    });
  }

  /// Development only: pretends the motorbike stopped for 7 minutes.
  void debugSimulateStop() {
    if (_leg != _Leg.toDestination || _stopped) return;
    _stopped = true;
    _emit(const SafetyCheckRequested());
  }

  @override
  void answerSafetyCheck({required bool fine}) => _stopped = false;

  @override
  void sendSos({required bool automatic}) {}

  @override
  void submitReview({required int stars, required String comment}) {}

  @override
  void cancel({String? reason}) {
    _finish();
    _events?.close();
    _events = null;
  }

  void _finish() {
    _leg = _Leg.done;
    _ticker?.cancel();
    _ticker = null;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  void _say(String text, {bool automatic = false}) => _emit(
    MessageReceived(ChatMessage(ChatAuthor.driver, text, automatic: automatic)),
  );

  void _emit(TripEvent event) {
    final events = _events;
    if (events != null && !events.isClosed) events.add(event);
  }

  void _later(Duration delay, void Function() action) =>
      _timers.add(Timer(delay, action));
}

final tripServiceProvider = Provider<TripService>((ref) {
  final service = FakeTripService(routing: ref.read(routingServiceProvider));
  ref.onDispose(service.cancel);
  return service;
});
