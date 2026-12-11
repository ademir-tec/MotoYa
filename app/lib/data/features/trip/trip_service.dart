import 'package:motoya/data/features/places/routing_service.dart';
import 'package:motoya/domain/demo_controls.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';

class FakeTripService implements TripService, DemoTripControl {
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

  var _leg = ModuleTripServiceLeg.done;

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

    _leg = ModuleTripServiceLeg.toPickup;

    _seconds = 0;

    _surcharge = 0;

    _saidNear = false;

    _stopped = false;

    _driverStart = _startFor(trip);

    _approach = [_driverStart, trip.draft.pickup];

    routing?.route(_driverStart, trip.draft.pickup).then((route) {
      if (!identical(_trip, trip)) return;

      _approach = route.points;

      _emit(DriverRoute(route.points));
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
      case ModuleTripServiceLeg.toPickup:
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
          _leg = ModuleTripServiceLeg.waiting;

          _seconds = 0;

          _emit(const DriverArrived());

          _say('Ya llegué', automatic: true);
        }

      case ModuleTripServiceLeg.waiting:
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

      case ModuleTripServiceLeg.toDestination:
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

      case ModuleTripServiceLeg.boarding:
      case ModuleTripServiceLeg.done:
        break;
    }
  }

  @override
  void sendMessage(String text) {
    if (_leg == ModuleTripServiceLeg.done) return;

    _later(
      const Duration(milliseconds: 1400),

      () => _say(_replies[text] ?? 'Ok'),
    );
  }

  @override
  void notifyBoarded() {
    if (_leg != ModuleTripServiceLeg.waiting) return;

    _leg = ModuleTripServiceLeg.boarding;

    // The driver types the PIN on their phone.

    _later(const Duration(milliseconds: 1500), () {
      _leg = ModuleTripServiceLeg.toDestination;

      _seconds = 0;

      _emit(const TripStarted());
    });
  }

  /// Development only: pretends the motorbike stopped for 7 minutes.

  @override
  void debugSimulateStop() {
    if (_leg != ModuleTripServiceLeg.toDestination || _stopped) return;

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
  Future<String?> cancel({String? reason}) async {
    _finish();

    _events?.close();

    _events = null;

    return null;
  }

  void _finish() {
    _leg = ModuleTripServiceLeg.done;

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
