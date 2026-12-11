import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/driver/driver_profile.dart';
import 'package:motoya/composition/features/driver/driver_trip_service.dart';
import 'package:motoya/composition/features/places/routing_service.dart';
import 'package:motoya/domain/features/driver/driver_request_service.dart';
import 'package:motoya/domain/features/driver/driver_trip_controller.dart';
import 'package:motoya/domain/features/driver/driver_trip_service.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';

class DriverTripState {
  const DriverTripState({
    this.phase = DriverTripPhase.none,

    this.trip,

    this.position,

    this.route,

    this.waited = Duration.zero,

    this.surcharge = 0,

    this.pinTriesLeft = maxPinTries,

    this.pinLocked = false,

    this.closing,

    this.messages = const [],

    this.readMessages = 0,

    this.notice,
  });

  final DriverTripPhase phase;

  final DriverTripStart? trip;

  final GeoPoint? position;

  /// The leg being driven: to the pickup, then to the destination.

  final RouteResult? route;

  final Duration waited;

  final double surcharge;

  final int pinTriesLeft;

  final bool pinLocked;

  final TripClosing? closing;

  final List<ChatMessage> messages;

  final int readMessages;

  /// What the server refused, for the driver to read once.

  final String? notice;

  IncomingRequest get request => trip!.request;

  bool get isLive =>
      phase == DriverTripPhase.toPickup ||
      phase == DriverTripPhase.waiting ||
      phase == DriverTripPhase.onTrip;

  GeoPoint get target =>
      phase == DriverTripPhase.onTrip ? request.destination : request.pickup;

  double? get kmToTarget => position?.distanceKmTo(target);

  bool get canArrive =>
      phase == DriverTripPhase.toPickup &&
      (kmToTarget ?? double.infinity) <= arriveWithinKm;

  bool get nearDestination =>
      phase == DriverTripPhase.onTrip &&
      (kmToTarget ?? double.infinity) <= finishWithinKm;

  /// Still at the agreed point: [WaitRules.noShowWithinMeters] or closer.

  bool get atPickup =>
      (position?.distanceKmTo(request.pickup) ?? double.infinity) * 1000 <=
      WaitRules.noShowWithinMeters;

  /// RN-35: after [WaitRules.noShowAfter], and only at the pickup, the

  /// driver may cancel as a no-show.

  bool get noShowReady => waited >= WaitRules.noShowAfter && atPickup;

  int get unreadMessages => messages
      .skip(readMessages)
      .where((m) => m.author == ChatAuthor.passenger)
      .length;

  DriverTripState copyWith({
    DriverTripPhase? phase,

    GeoPoint? position,

    RouteResult? route,

    Duration? waited,

    double? surcharge,

    int? pinTriesLeft,

    bool? pinLocked,

    TripClosing? closing,

    List<ChatMessage>? messages,

    int? readMessages,

    String? Function()? notice,
  }) {
    return DriverTripState(
      phase: phase ?? this.phase,

      trip: trip,

      position: position ?? this.position,

      route: route ?? this.route,

      waited: waited ?? this.waited,

      surcharge: surcharge ?? this.surcharge,

      pinTriesLeft: pinTriesLeft ?? this.pinTriesLeft,

      pinLocked: pinLocked ?? this.pinLocked,

      closing: closing ?? this.closing,

      messages: messages ?? this.messages,

      readMessages: readMessages ?? this.readMessages,

      notice: notice != null ? notice() : this.notice,
    );
  }
}

class DriverTripController extends Notifier<DriverTripState> {
  late DriverTripService _service;

  late DriverPositionFeed _feed;

  late RoutingService _routing;

  StreamSubscription<DriverTripEvent>? _events;

  StreamSubscription<GeoPoint>? _positions;

  /// A step waiting for the server: a second tap meanwhile does nothing.

  bool _busy = false;

  /// One server step at a time, so a double tap sends it once (the owner,

  /// 30 Sep 2026). What the server refuses reaches the driver as a

  /// [DriverTripState.notice]; null then.

  Future<T?> _step<T>(Future<T> Function() action) async {
    if (_busy) return null;

    _busy = true;

    try {
      return await action();
    } on DriverTripFailure catch (e) {
      if (ref.mounted) state = state.copyWith(notice: () => e.message);

      return null;
    } finally {
      _busy = false;
    }
  }

  void clearNotice() => state = state.copyWith(notice: () => null);

  @override
  DriverTripState build() {
    // Kept in fields: `ref` cannot be read inside onDispose.

    _service = ref.read(driverTripServiceProvider);

    _feed = ref.read(driverPositionFeedProvider);

    _routing = ref.read(routingServiceProvider);

    ref.onDispose(_stop);

    return const DriverTripState();
  }

  Future<void> start(DriverTripStart trip, GeoPoint from) async {
    _stop();

    state = DriverTripState(
      phase: DriverTripPhase.toPickup,

      trip: trip,

      position: from,

      messages: [
        ChatMessage(
          ChatAuthor.system,

          'Chat abierto con ${trip.request.passengerName}. Se cierra al '
          'terminar el viaje.',
        ),
      ],

      readMessages: 1,
    );

    _events = _service.open(trip).listen(_onEvent);

    await _drive(from, trip.request.pickup, DriverTripPhase.toPickup);
  }

  /// Plans the leg with the routing service and follows the phone's

  /// position along it.

  Future<void> _drive(GeoPoint from, GeoPoint to, DriverTripPhase leg) async {
    final route = await _routing.route(from, to);

    if (!ref.mounted || state.phase != leg) return;

    state = state.copyWith(route: route);

    _service.publishRoute(
      route.points,

      toPickup: leg == DriverTripPhase.toPickup,
    );

    unawaited(_positions?.cancel());

    _positions = _feed
        .follow(route.points)
        .listen(
          (p) {
            if (state.phase != leg) return;

            state = state.copyWith(position: p);

            _service.updatePosition(p);
          },
          onError: (Object _) {
            if (!ref.mounted || !state.isLive) return;
            state = state.copyWith(
              notice: () => 'Se perdió la ubicación. Actívala para continuar la navegación.',
            );
          },
        );
  }

  void _onEvent(DriverTripEvent event) {
    if (!state.isLive) return;

    switch (event) {
      case PassengerMessage(:final message):
        state = state.copyWith(messages: [...state.messages, message]);

      case WaitTick(:final waited, :final surcharge):
        if (state.phase == DriverTripPhase.waiting) {
          state = state.copyWith(waited: waited, surcharge: surcharge);
        }

      case PassengerCancelled(:final reason):
        unawaited(_positions?.cancel());

        state = state.copyWith(
          phase: DriverTripPhase.passengerCancelled,

          messages: [
            ...state.messages,

            ChatMessage(
              ChatAuthor.system,

              reason.isEmpty
                  ? '${state.request.passengerName} canceló el viaje'
                  : '${state.request.passengerName} canceló: $reason',
            ),
          ],
        );
    }
  }

  /// "Llegué" (RN-31). The chat tells the passenger automatically.

  Future<bool> arrived() async {
    final position = state.position;

    if (!state.canArrive || position == null) return false;

    final done = await _step(() => _service.markArrived(position));

    if (done != true || !ref.mounted) return false;

    unawaited(_positions?.cancel());

    state = state.copyWith(
      phase: DriverTripPhase.waiting,

      messages: [
        ...state.messages,

        const ChatMessage(ChatAuthor.driver, 'Ya llegué', automatic: true),
      ],

      readMessages: state.messages.length + 1,
    );

    return true;
  }

  /// "Inicié viaje" only with the passenger's PIN (RN-62).

  Future<PinResult?> enterPin(String pin) async {
    if (state.phase != DriverTripPhase.waiting || state.pinLocked) return null;

    final result = await _step(
      () => _service.checkPin(pin, state.position ?? state.request.pickup),
    );

    if (result == null || !ref.mounted) return null;

    switch (result) {
      case PinAccepted():
        state = state.copyWith(
          phase: DriverTripPhase.onTrip,

          messages: [
            ...state.messages,

            const ChatMessage(ChatAuthor.system, 'Viaje iniciado con el PIN'),
          ],
        );

        unawaited(
          _drive(
            state.position ?? state.request.pickup,

            state.request.destination,

            DriverTripPhase.onTrip,
          ),
        );

      case PinWrong(:final triesLeft):
        state = state.copyWith(pinTriesLeft: triesLeft);

      case PinLocked():
        state = state.copyWith(pinTriesLeft: 0, pinLocked: true);
    }

    return result;
  }

  Future<void> finish() async {
    if (state.phase != DriverTripPhase.onTrip) return;

    final closing = await _step(
      () => _service.finishTrip(state.position ?? state.request.destination),
    );

    if (closing == null || !ref.mounted) return;

    ref
        .read(driverEarningsProvider.notifier)
        .add(closing.total, state.request.payment);

    unawaited(_positions?.cancel());

    state = state.copyWith(phase: DriverTripPhase.finished, closing: closing);
  }

  Future<void> noShow() async {
    if (state.phase != DriverTripPhase.waiting || !state.noShowReady) return;

    // The server checks the time and the position again.

    final accepted = await _step(() => _service.noShow(state.position!));

    if (!ref.mounted || accepted != true) return;

    state = state.copyWith(phase: DriverTripPhase.noShow);
  }

  Future<void> cancel(String reason) async {
    if (!state.isLive) return;

    final done = await _step(() async {
      await _service.cancel(reason);

      return true;
    });

    if (done == true && ref.mounted) reset();
  }

  void sendMessage(String text) {
    final clean = text.trim();

    if (clean.isEmpty || !state.isLive) return;

    state = state.copyWith(
      messages: [...state.messages, ChatMessage(ChatAuthor.driver, clean)],

      readMessages: state.messages.length + 1,
    );

    _service.sendMessage(clean);
  }

  void markChatRead() =>
      state = state.copyWith(readMessages: state.messages.length);

  void ratePassenger(int stars) {
    _service.ratePassenger(stars);

    reset();
  }

  void reset() {
    _stop();

    state = const DriverTripState();
  }

  void _stop() {
    _events?.cancel();

    _events = null;

    _positions?.cancel();

    _positions = null;

    _service.close();
  }
}
