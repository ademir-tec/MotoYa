import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/demo.dart';
import '../fare/fare_rules.dart';
import '../places/location_service.dart';
import '../places/place.dart';
import 'driver_presence.dart';
import 'driver_request_service.dart';
import 'wallet.dart';

export 'wallet.dart' show DriverAccount, driverAccountProvider;

class DriverHomeState {
  const DriverHomeState({
    required this.account,
    required this.now,
    this.online = false,
    this.request,
    this.counter = 0,
    this.sentPrice,
    this.outcome,
    this.missedForBalance = 0,
    this.position,
    this.locating = false,
    this.locationProblem,
    this.outsideArea = false,
  });

  final DriverAccount account;
  final DateTime now;
  final bool online;

  /// The phone's GPS while online; null before the first fix.
  final GeoPoint? position;

  /// Asking for the permission and the first fix before going online.
  final bool locating;

  /// Why the driver could not go online (RF-C06).
  final LocationProblem? locationProblem;

  /// The GPS says the driver is outside the service area.
  final bool outsideArea;
  final IncomingRequest? request;

  /// The counter-offer the driver is preparing (RN-06).
  final double counter;

  /// What the driver answered; null until they answer.
  final double? sentPrice;
  final AnswerOutcome? outcome;

  /// Requests the balance could not cover since going online (RN-12).
  final int missedForBalance;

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

  double get minCounter => request!.offer + DriverRules.counterStep;
  double get maxCounter => request!.offer + DriverRules.maxCounterExtra;

  DriverHomeState copyWith({
    bool? online,
    IncomingRequest? request,
    bool clearRequest = false,
    double? counter,
    double? sentPrice,
    AnswerOutcome? outcome,
    DriverAccount? account,
    int? missedForBalance,
    GeoPoint? position,
    bool? locating,
    LocationProblem? locationProblem,
    bool clearProblem = false,
    bool? outsideArea,
  }) {
    final clear = clearRequest;
    return DriverHomeState(
      account: account ?? this.account,
      now: now,
      online: online ?? this.online,
      request: clear ? null : request ?? this.request,
      counter: counter ?? this.counter,
      sentPrice: clear ? null : sentPrice ?? this.sentPrice,
      outcome: clear ? null : outcome ?? this.outcome,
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
  StreamSubscription<IncomingRequest>? _subscription;
  StreamSubscription<GeoPoint>? _tracking;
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
      state = state.copyWith(online: false, clearRequest: true);
      return;
    }
    if (state.online || state.locating) return;
    state = state.copyWith(
      locating: true,
      clearProblem: true,
      outsideArea: false,
    );
    final found = await ref.read(locationServiceProvider).current();
    if (!ref.mounted) return;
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
      clearRequest: true,
    );
    _presence.publish(fakeMe.id, at);
    _subscription = _service.goOnline(at).listen(_onRequest);
    _tracking = ref.read(locationTrackerProvider).track().listen((p) {
      if (!inServiceArea(p) && demoMode) return;
      state = state.copyWith(position: p);
      if (state.outcome != AnswerOutcome.chosen) {
        _presence.publish(fakeMe.id, p);
      }
    });
  }

  void _onRequest(IncomingRequest request) {
    // One request at a time; the next comes after this one is settled.
    if (state.request != null) return;
    // The server does not send it when the balance falls short (RN-12);
    // the fake sends everything, so the check lives here for now.
    if (!state.covers(request)) {
      _service.skip(request);
      state = state.copyWith(missedForBalance: state.missedForBalance + 1);
      return;
    }
    state = state.copyWith(
      request: request,
      counter: request.offer + DriverRules.counterStep,
    );
  }

  void changeCounter(double delta) {
    if (state.request == null || state.sentPrice != null) return;
    final next = ((state.counter + delta) * 10).round() / 10;
    if (next < state.minCounter - 1e-9 || next > state.maxCounter + 1e-9) {
      return;
    }
    state = state.copyWith(counter: next);
  }

  Future<void> accept() => _answer(state.request?.offer);

  Future<void> sendCounter() => _answer(state.counter);

  /// RN-06: one answer per offer.
  Future<void> _answer(double? price) async {
    final request = state.request;
    if (request == null || price == null || state.sentPrice != null) return;
    state = state.copyWith(sentPrice: price);
    final outcome = await _service.answer(request, price);
    // The screen may be gone by now.
    if (!ref.mounted || !identical(state.request, request)) return;
    state = state.copyWith(outcome: outcome);
    // Busy with a trip: passengers stop seeing the motorbike as free.
    if (outcome == AnswerOutcome.chosen) _presence.remove(fakeMe.id);
  }

  void skip() {
    final request = state.request;
    if (request == null || state.sentPrice != null) return;
    _service.skip(request);
    state = state.copyWith(clearRequest: true);
  }

  /// Back to waiting for the next request.
  void dismissOutcome() {
    final request = state.request;
    // Until the driver's trip screen exists, a won request just ends here.
    if (request != null && state.outcome == AnswerOutcome.chosen) {
      _service.skip(request);
    }
    state = state.copyWith(clearRequest: true);
    final at = state.position;
    if (state.online && at != null) _presence.publish(fakeMe.id, at);
  }

  void _stop() {
    _subscription?.cancel();
    _subscription = null;
    _tracking?.cancel();
    _tracking = null;
    _presence.remove(fakeMe.id);
    _service.goOffline();
  }
}

final driverHomeProvider =
    NotifierProvider<DriverHomeController, DriverHomeState>(
      DriverHomeController.new,
    );
