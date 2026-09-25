import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../fare/fare_rules.dart';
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
  });

  final DriverAccount account;
  final DateTime now;
  final bool online;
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

  /// RN-12: not even the smallest commission is covered.
  bool get needsTopUp =>
      !inLaunch &&
      (account.balance < DriverRules.commission(0) || missedForBalance > 0);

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
    );
  }
}

class DriverHomeController extends Notifier<DriverHomeState> {
  StreamSubscription<IncomingRequest>? _subscription;
  late DriverRequestService _service;

  @override
  DriverHomeState build() {
    // Kept in a field: `ref` cannot be read inside onDispose.
    _service = ref.read(driverRequestServiceProvider);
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

  void setOnline(bool online) {
    if (online == state.online) return;
    _stop();
    state = state.copyWith(online: online, clearRequest: true);
    if (online) {
      _subscription = _service.goOnline(fakeDriverPosition).listen(_onRequest);
    }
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
  }

  void _stop() {
    _subscription?.cancel();
    _subscription = null;
    _service.goOffline();
  }
}

final driverHomeProvider =
    NotifierProvider<DriverHomeController, DriverHomeState>(
      DriverHomeController.new,
    );
