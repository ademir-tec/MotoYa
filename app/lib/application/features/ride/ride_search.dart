import 'dart:async';

import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/ride/offer_service.dart';
import 'package:motoya/domain/features/ride/ride_search_controller.dart';

class RideSearchState {
  const RideSearchState({
    this.status = SearchStatus.idle,

    this.draft,

    this.offer = 0,

    this.sentOffer = 0,

    this.offers = const {},

    this.radiusIndex = 0,

    this.noDrivers = false,

    this.accepted,

    this.pin,

    this.tripId,

    this.failure,

    this.accepting = false,
  });

  final SearchStatus status;

  final RideDraft? draft;

  /// The price shown in the selector, possibly not sent yet.

  final double offer;

  /// The price drivers received last.

  final double sentOffer;

  final Map<String, DriverOffer> offers;

  final int radiusIndex;

  final bool noDrivers;

  final DriverOffer? accepted;

  /// Four-digit code the passenger tells the driver to start the trip (RN-62).

  final String? pin;

  final String? tripId;

  /// What the server refused (an offer out of range, a suspended account,

  /// a driver who took another trip), in words for the passenger.

  final String? failure;

  /// Waiting for the server to open the trip.

  final bool accepting;

  double get radiusKm => searchRadii[radiusIndex];

  bool get offerChanged => (offer - sentOffer).abs() > 1e-9;

  /// Drivers who accepted the passenger's price come first (RN-68); within

  /// them, better ranks first, then who arrives sooner.

  List<DriverOffer> get acceptedOffers =>
      offers.values.where((o) => o.price <= sentOffer + 1e-9).toList()..sort(
        (a, b) => a.driver.rank.index.compareTo(b.driver.rank.index) != 0
            ? a.driver.rank.index.compareTo(b.driver.rank.index)
            : a.etaMinutes.compareTo(b.etaMinutes),
      );

  List<DriverOffer> get counterOffers =>
      offers.values.where((o) => o.price > sentOffer + 1e-9).toList()..sort(
        (a, b) => a.price != b.price
            ? a.price.compareTo(b.price)
            : a.driver.rank.index.compareTo(b.driver.rank.index),
      );

  RideSearchState copyWith({
    SearchStatus? status,

    RideDraft? draft,

    double? offer,

    double? sentOffer,

    Map<String, DriverOffer>? offers,

    int? radiusIndex,

    bool? noDrivers,

    DriverOffer? accepted,

    String? pin,

    String? tripId,

    String? failure,

    bool clearFailure = false,

    bool? accepting,
  }) {
    return RideSearchState(
      status: status ?? this.status,

      draft: draft ?? this.draft,

      offer: offer ?? this.offer,

      sentOffer: sentOffer ?? this.sentOffer,

      offers: offers ?? this.offers,

      radiusIndex: radiusIndex ?? this.radiusIndex,

      noDrivers: noDrivers ?? this.noDrivers,

      accepted: accepted ?? this.accepted,

      pin: pin ?? this.pin,

      tripId: tripId ?? this.tripId,

      failure: clearFailure ? null : failure ?? this.failure,

      accepting: accepting ?? this.accepting,
    );
  }
}

class RideSearchUseCase {
  StreamSubscription<DriverOffer>? _subscription;

  Timer? _radiusTimer;

  final _rejected = <String>{};

  final OfferService _service;

  RideSearchUseCase(this._service, {required this.onChanged});
  final void Function(RideSearchState) onChanged;
  bool _disposed = false;
  RideSearchState _state = const RideSearchState();
  RideSearchState get state => _state;
  set state(RideSearchState next) {
    _state = next;
    if (!_disposed) onChanged(next);
  }

  void dispose() {
    _disposed = true;
    _stop();
  }

  void start(RideDraft draft) {
    // A double tap on "Buscar moto": the same search is already going.

    final current = state.draft;

    if (state.status == SearchStatus.searching &&
        current != null &&
        current.pickup == draft.pickup &&
        current.destination == draft.destination &&
        current.offer == draft.offer) {
      return;
    }

    _stop();

    _rejected.clear();

    state = RideSearchState(
      status: SearchStatus.searching,

      draft: draft,

      offer: draft.offer,

      sentOffer: draft.offer,
    );

    _subscription = _service
        .request(
          RideRequest(
            recommended: draft.recommended,

            offer: draft.offer,

            pickupName: draft.pickupAddress,

            destinationName: draft.destinationAddress,

            pickup: draft.pickup,

            destination: draft.destination,

            distanceKm: draft.distanceKm,

            payment: draft.payment,
            quote: draft.quote,
          ),
        )
        .listen(
          _onOffer,

          onError: (Object e) {
            state = state.copyWith(
              failure: e is RideFailure ? e.message : 'No se pudo buscar moto',
            );
          },
        );

    _radiusTimer = Timer.periodic(radiusStep, (_) => _widenIfNobodyAnswered());
  }

  void _onOffer(DriverOffer offer) {
    final ignored =
        state.status != SearchStatus.searching ||
        _rejected.contains(offer.driver.id);

    if (ignored) return;

    state = state.copyWith(
      offers: {...state.offers, offer.driver.id: offer},

      noDrivers: false,
    );
  }

  void _widenIfNobodyAnswered() {
    if (state.offers.isNotEmpty) return;

    if (state.radiusIndex < searchRadii.length - 1) {
      state = state.copyWith(radiusIndex: state.radiusIndex + 1);
    } else {
      state = state.copyWith(noDrivers: true);

      _radiusTimer?.cancel();
    }
  }

  void changeOffer(double delta) {
    final draft = state.draft;

    if (draft == null) return;

    final bounds = draft.quote == null
        ? FareRules.bounds(draft.recommended)
        : (min: draft.quote!.min, max: draft.quote!.max);

    final next = ((state.offer + delta) * 10).round() / 10;

    if (next < bounds.min - 1e-9 || next > bounds.max + 1e-9) return;

    state = state.copyWith(offer: next);
  }

  /// A price the passenger typed by hand; still has to be sent again.

  void setOffer(double value) {
    final draft = state.draft;

    if (draft == null) return;

    final bounds = draft.quote == null
        ? FareRules.bounds(draft.recommended)
        : (min: draft.quote!.min, max: draft.quote!.max);
    if (!value.isFinite || value < bounds.min || value > bounds.max) return;

    state = state.copyWith(offer: value);
  }

  void resendOffer() {
    state = state.copyWith(sentOffer: state.offer, clearFailure: true);

    _service.updatePassengerOffer(state.offer);
  }

  void reject(String driverId) {
    _rejected.add(driverId);

    state = state.copyWith(offers: {...state.offers}..remove(driverId));
  }

  /// The server opens the trip and gives the PIN (RN-62). If the driver

  /// is gone meanwhile, their offer leaves the list and the search goes on.

  Future<void> accept(String driverId) async {
    final offer = state.offers[driverId];

    if (offer == null || state.accepting) return;

    state = state.copyWith(accepting: true, clearFailure: true);

    try {
      final ride = await _service.accept(offer);

      if (_disposed) return;

      _subscription?.cancel();

      _subscription = null;

      _radiusTimer?.cancel();

      _radiusTimer = null;

      state = state.copyWith(
        status: SearchStatus.assigned,

        accepted: offer,

        pin: ride.pin,

        tripId: ride.tripId,

        accepting: false,
      );
    } on RideFailure catch (e) {
      if (_disposed) return;

      state = state.copyWith(
        offers: {...state.offers}..remove(driverId),

        failure: e.message,

        accepting: false,
      );
    }
  }

  /// [reason] when the passenger cancels (RF-P12); none when the app just

  /// clears a finished search.

  void cancel({String? reason}) {
    _stop(reason: reason);

    state = const RideSearchState();
  }

  void _stop({String? reason}) {
    _subscription?.cancel();

    _subscription = null;

    _radiusTimer?.cancel();

    _radiusTimer = null;

    _service.cancel(reason: reason);
  }
}
