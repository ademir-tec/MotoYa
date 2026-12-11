import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/driver/driver_presence.dart';
import 'package:motoya/composition/features/driver/driver_request_service.dart';
import 'package:motoya/composition/features/driver/wallet.dart';
import 'package:motoya/composition/features/places/location_service.dart';
import 'package:motoya/composition/runtime.dart';
import 'package:motoya/domain/features/driver/driver_presence.dart';
import 'package:motoya/domain/features/driver/driver_request_service.dart';
import 'package:motoya/domain/features/driver/wallet.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/places/location_service.dart';
import 'package:motoya/domain/features/places/place.dart';

class DriverHomeState {
  const DriverHomeState({
    required this.account,

    required this.now,

    this.online = false,

    this.requests = const [],

    this.closed = const {},

    this.answered,

    this.sentPrice,

    this.outcome,

    this.tripId,

    this.counterFor,

    this.counter = 0,

    this.notice,

    this.missedForBalance = 0,

    this.position,

    this.locating = false,

    this.locationProblem,

    this.outsideArea = false,
  });

  final DriverAccount account;

  final DateTime now;

  final bool online;

  /// Open requests near the driver, oldest first (RF-C07).

  final List<IncomingRequest> requests;

  /// Requests that are no longer open. They stay a moment, greyed out,

  /// so the list does not move under the driver's finger.

  final Set<String> closed;

  /// The request the driver answered, while the passenger decides and,

  /// once chosen, during the trip. One at a time (RN-06).

  final IncomingRequest? answered;

  /// What the driver answered; null until they answer.

  final double? sentPrice;

  final AnswerOutcome? outcome;

  /// The trip the server opened when the passenger chose this driver.

  final String? tripId;

  /// The request whose counter-offer is being prepared, and its price.

  final String? counterFor;

  final double counter;

  /// A short message about the last answer: "Ana eligió a otro

  /// conductor".

  final String? notice;

  /// Requests the balance could not cover since going online (RN-12).

  final int missedForBalance;

  /// The phone's GPS while online; null before the first fix.

  final GeoPoint? position;

  /// Asking for the permission and the first fix before going online.

  final bool locating;

  /// Why the driver could not go online (RF-C06).

  final LocationProblem? locationProblem;

  /// The GPS says the driver is outside the service area.

  final bool outsideArea;

  bool get inLaunch => account.inLaunchAt(now);

  /// RN-29: seven days before the end, remind the driver to top up.

  bool get launchEndingSoon =>
      inLaunch && account.launchEndsAt!.difference(now).inDays < 7;

  bool get lowBalance => !inLaunch && account.balance < DriverRules.lowBalance;

  /// RN-12: the balance is used up, or a request could not be covered.

  bool get needsTopUp =>
      !inLaunch && (account.balance <= 0 || missedForBalance > 0);

  /// What MotoYa will deduct for [r]: nothing in the launch month.

  double commissionFor(IncomingRequest r) =>
      inLaunch ? 0 : DriverRules.commission(r.distanceKm);

  /// RN-12: the balance covers the commission of [r].

  bool covers(IncomingRequest r) => account.balance + 1e-9 >= commissionFor(r);

  /// Waiting for a passenger's decision: the other requests wait.

  bool get waitingAnswer => answered != null && outcome == null;

  IncomingRequest? get _counterRequest {
    for (final r in requests) {
      if (r.id == counterFor) return r;
    }

    return null;
  }

  double get minCounter =>
      (_counterRequest?.offer ?? 0) + DriverRules.counterStep;

  double get maxCounter =>
      (_counterRequest?.offer ?? 0) + DriverRules.maxCounterExtra;

  DriverHomeState copyWith({
    bool? online,

    List<IncomingRequest>? requests,

    Set<String>? closed,

    IncomingRequest? answered,

    double? sentPrice,

    AnswerOutcome? outcome,

    String? tripId,

    bool clearAnswer = false,

    String? counterFor,

    double? counter,

    bool clearCounter = false,

    String? notice,

    bool clearNotice = false,

    DriverAccount? account,

    int? missedForBalance,

    GeoPoint? position,

    bool? locating,

    LocationProblem? locationProblem,

    bool clearProblem = false,

    bool? outsideArea,
  }) {
    return DriverHomeState(
      account: account ?? this.account,

      now: now,

      online: online ?? this.online,

      requests: requests ?? this.requests,

      closed: closed ?? this.closed,

      answered: clearAnswer ? null : answered ?? this.answered,

      sentPrice: clearAnswer ? null : sentPrice ?? this.sentPrice,

      outcome: clearAnswer ? null : outcome ?? this.outcome,

      tripId: clearAnswer ? null : tripId ?? this.tripId,

      counterFor: clearCounter ? null : counterFor ?? this.counterFor,

      counter: counter ?? this.counter,

      notice: clearNotice ? null : notice ?? this.notice,

      missedForBalance: missedForBalance ?? this.missedForBalance,

      position: position ?? this.position,

      locating: locating ?? this.locating,

      locationProblem: clearProblem
          ? null
          : locationProblem ?? this.locationProblem,

      outsideArea: outsideArea ?? this.outsideArea,
    );
  }
}

class DriverHomeController extends Notifier<DriverHomeState> {
  StreamSubscription<RequestEvent>? _subscription;

  StreamSubscription<GeoPoint>? _tracking;

  final _removals = <Timer>[];
  int _connectionGeneration = 0;

  /// How long a closed request stays on screen before it leaves.

  static const closedFor = Duration(seconds: 2);

  late DriverRequestService _service;

  late DriverPresenceService _presence;

  @override
  DriverHomeState build() {
    // Kept in a field: `ref` cannot be read inside onDispose.

    _service = ref.read(driverRequestServiceProvider);

    _presence = ref.read(driverPresenceProvider);

    ref.onDispose(_stop);

    ref.listen(driverAccountProvider, (_, account) {
      final topped = account.balance > state.account.balance;

      state = state.copyWith(
        account: account,

        missedForBalance: topped ? 0 : null,
      );
    });

    return DriverHomeState(
      account: ref.read(driverAccountProvider),

      now: DateTime.now(),
    );
  }

  /// Going online needs the phone's position: requests come from

  /// passengers near it, and passengers see the motorbike on their map

  /// (RF-C06, RF-C24). The screen shows the location notice first.

  Future<void> setOnline(bool online) async {
    if (!online) {
      _stop();

      state = state.copyWith(
        online: false,
        locating: false,

        requests: const [],

        closed: const {},

        clearAnswer: true,

        clearCounter: true,

        clearNotice: true,
      );

      return;
    }

    if (state.online || state.locating) return;

    state = state.copyWith(
      locating: true,

      clearProblem: true,

      outsideArea: false,
    );

    final generation = ++_connectionGeneration;
    final found = await ref.read(locationServiceProvider).current();

    if (!ref.mounted || generation != _connectionGeneration) return;

    var at = found.point;

    if (at == null) {
      state = state.copyWith(locating: false, locationProblem: found.problem);

      return;
    }

    if (!inServiceArea(at)) {
      // Demo builds are tested far from Huamanga: they start at the

      // Plaza Mayor instead.

      if (!demoMode) {
        state = state.copyWith(locating: false, outsideArea: true);

        return;
      }

      at = fakeDriverPosition;
    }

    state = state.copyWith(
      online: true,

      locating: false,

      position: at,

      requests: const [],

      clearAnswer: true,

      clearCounter: true,

      clearNotice: true,
    );

    _presence.publish(ownDriverKey, at);

    _subscription = _service.goOnline(at).listen(_onEvent);

    _tracking = ref
        .read(locationTrackerProvider)
        .track()
        .listen(
          (p) {
            if (!state.online || (!inServiceArea(p) && demoMode)) return;
            state = state.copyWith(position: p);
            if (state.outcome != AnswerOutcome.chosen) {
              _presence.publish(ownDriverKey, p);
            }
          },
          onError: (Object error) {
            _locationLost(
              error is LocationUnavailable
                  ? error.problem
                  : LocationProblem.serviceOff,
            );
          },
        );
  }

  void _locationLost(LocationProblem problem) {
    if (!ref.mounted || !state.online) return;
    _stop();
    state = state.copyWith(
      online: false,
      locating: false,
      requests: const [],
      closed: const {},
      clearAnswer: true,
      clearCounter: true,
      clearNotice: true,
      locationProblem: problem,
    );
  }

  void _onEvent(RequestEvent event) {
    if (!state.online) return;
    switch (event) {
      case RequestArrived(:final request):

        // The server does not send it when the balance falls short

        // (RN-12); the fake sends everything, so the check lives here.

        if (!state.covers(request)) {
          _service.skip(request);

          state = state.copyWith(missedForBalance: state.missedForBalance + 1);

          return;
        }

        state = state.copyWith(requests: [...state.requests, request]);

      case RequestWithdrawn(:final id):
        if (state.answered?.id == id) return;

        state = state.copyWith(
          closed: {...state.closed, id},

          clearCounter: state.counterFor == id,
        );

        _removals.add(Timer(closedFor, () => _remove(id)));
    }
  }

  void _remove(String id) {
    if (!ref.mounted) return;

    state = state.copyWith(
      requests: [
        for (final r in state.requests)
          if (r.id != id) r,
      ],

      closed: {...state.closed}..remove(id),
    );
  }

  Future<void> accept(IncomingRequest request) =>
      _answer(request, request.offer);

  /// Opens the counter-offer for [request], S/ 0.50 above it (RN-06).

  void openCounter(IncomingRequest request) {
    if (!state.online ||
        state.waitingAnswer ||
        state.closed.contains(request.id)) {
      return;
    }

    state = state.copyWith(
      counterFor: request.id,

      counter: request.offer + DriverRules.counterStep,
    );
  }

  void closeCounter() => state = state.copyWith(clearCounter: true);

  void changeCounter(double delta) {
    if (state.counterFor == null || state.waitingAnswer) return;

    final next = ((state.counter + delta) * 10).round() / 10;

    if (next < state.minCounter - 1e-9 || next > state.maxCounter + 1e-9) {
      return;
    }

    state = state.copyWith(counter: next);
  }

  Future<void> sendCounter() async {
    for (final r in state.requests) {
      if (r.id == state.counterFor) return _answer(r, state.counter);
    }
  }

  /// RN-06: one answer per offer, and one pending answer at a time.

  Future<void> _answer(IncomingRequest request, double price) async {
    if (!state.online ||
        state.answered != null ||
        state.closed.contains(request.id)) {
      return;
    }
    // Reserve the answer immediately while checking GPS; prevent double taps.
    state = state.copyWith(
      answered: request,
      sentPrice: price,
      clearCounter: true,
      clearNotice: true,
    );
    var available = false;
    try {
      available = await ref.read(locationServiceProvider).isGranted();
    } on Exception {
      available = false;
    }
    if (!ref.mounted || !state.online || state.answered?.id != request.id) {
      return;
    }
    if (!available) {
      _locationLost(LocationProblem.serviceOff);
      return;
    }

    final answer = await _service.answer(
      request,

      price,

      position: state.position,
    );

    final outcome = answer.outcome;

    // The screen may be gone by now.

    if (!ref.mounted || state.answered?.id != request.id) return;

    final rest = [
      for (final r in state.requests)
        if (r.id != request.id) r,
    ];

    if (outcome == AnswerOutcome.chosen) {
      state = state.copyWith(
        requests: rest,

        outcome: outcome,

        tripId: answer.tripId,
      );

      // Busy with a trip: passengers stop seeing the motorbike as free.

      _presence.remove(ownDriverKey);

      return;
    }

    state = state.copyWith(
      requests: rest,

      clearAnswer: true,

      notice:
          answer.problem ??
          (outcome == AnswerOutcome.choseAnother
              ? '${request.passengerName} eligió a otro conductor.'
              : 'La solicitud de ${request.passengerName} venció.'),
    );
  }

  void skip(IncomingRequest request) {
    if (state.answered?.id == request.id) return;

    _service.skip(request);

    state = state.copyWith(
      requests: [
        for (final r in state.requests)
          if (r.id != request.id) r,
      ],

      clearCounter: state.counterFor == request.id,
    );
  }

  void dismissNotice() => state = state.copyWith(clearNotice: true);

  /// Back to the open requests after the trip.

  void dismissOutcome() {
    state = state.copyWith(clearAnswer: true);

    final at = state.position;

    if (state.online && at != null) _presence.publish(ownDriverKey, at);
  }

  void _stop() {
    _connectionGeneration++;
    for (final t in _removals) {
      t.cancel();
    }

    _removals.clear();

    _subscription?.cancel();

    _subscription = null;

    _tracking?.cancel();

    _tracking = null;

    _presence.remove(ownDriverKey);

    _service.goOffline();
  }
}
