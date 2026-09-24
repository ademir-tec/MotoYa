import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../fare/fare_rules.dart';
import '../passenger/passenger_home_controller.dart';
import '../places/place.dart';
import 'offer_service.dart';

/// What the passenger is asking for, frozen when they tap "Buscar moto".
class RideDraft {
  const RideDraft({
    required this.pickupName,
    required this.destinationName,
    required this.pickup,
    required this.destination,
    required this.route,
    required this.distanceKm,
    required this.minutes,
    required this.recommended,
    required this.offer,
    required this.payment,
    this.rider,
    this.preferFemale = false,
  });

  final String pickupName;
  final String destinationName;
  final GeoPoint pickup;
  final GeoPoint destination;
  final List<GeoPoint> route;
  final double distanceKm;
  final int minutes;
  final double recommended;
  final double offer;
  final PaymentMethod payment;

  /// Who rides, when it is not the passenger (RN-65).
  final OtherRider? rider;

  /// "Prefiero conductora" (RN-64).
  final bool preferFemale;
}

enum SearchStatus { idle, searching, assigned }

/// Search radii and the wait before widening (RN-05).
const searchRadii = [1.5, 2.5, 3.0];
const radiusStep = Duration(seconds: 20);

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
    this.femaleFirst = false,
    this.femaleFallback = false,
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

  /// Only female drivers have the request so far (RN-64).
  final bool femaleFirst;

  /// No female driver answered; the request went to everyone (RN-64).
  final bool femaleFallback;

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
    bool? femaleFirst,
    bool? femaleFallback,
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
      femaleFirst: femaleFirst ?? this.femaleFirst,
      femaleFallback: femaleFallback ?? this.femaleFallback,
    );
  }
}

class RideSearchController extends Notifier<RideSearchState> {
  StreamSubscription<DriverOffer>? _subscription;
  Timer? _radiusTimer;
  final _rejected = <String>{};
  late OfferService _service;

  @override
  RideSearchState build() {
    // Kept in a field: `ref` cannot be read inside onDispose.
    _service = ref.read(offerServiceProvider);
    ref.onDispose(_stop);
    return const RideSearchState();
  }

  void start(RideDraft draft) {
    _stop();
    _rejected.clear();
    state = RideSearchState(
      status: SearchStatus.searching,
      draft: draft,
      offer: draft.offer,
      sentOffer: draft.offer,
      femaleFirst: draft.preferFemale,
    );
    _subscription = _service
        .request(
          RideRequest(
            recommended: draft.recommended,
            offer: draft.offer,
            femaleFirst: draft.preferFemale,
          ),
        )
        .listen(_onOffer);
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
    // RN-64: the first 20 s belong to female drivers; then everyone at the
    // same radius, before the radius grows.
    if (state.femaleFirst) {
      state = state.copyWith(femaleFirst: false, femaleFallback: true);
      _service.openToAll();
      return;
    }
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
    final bounds = FareRules.bounds(draft.recommended);
    final next = ((state.offer + delta) * 10).round() / 10;
    if (next < bounds.min - 1e-9 || next > bounds.max + 1e-9) return;
    state = state.copyWith(offer: next);
  }

  /// A price the passenger typed by hand; still has to be sent again.
  void setOffer(double value) {
    final draft = state.draft;
    if (draft == null) return;
    if (FareRules.offerError(value, draft.recommended) != null) return;
    state = state.copyWith(offer: value);
  }

  void resendOffer() {
    state = state.copyWith(sentOffer: state.offer);
    _service.updatePassengerOffer(state.offer);
  }

  void reject(String driverId) {
    _rejected.add(driverId);
    state = state.copyWith(offers: {...state.offers}..remove(driverId));
  }

  void accept(String driverId) {
    final offer = state.offers[driverId];
    if (offer == null) return;
    _stop();
    final pin = (1000 + math.Random.secure().nextInt(9000)).toString();
    state = state.copyWith(
      status: SearchStatus.assigned,
      accepted: offer,
      pin: pin,
    );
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

final rideSearchProvider =
    NotifierProvider<RideSearchController, RideSearchState>(
      RideSearchController.new,
    );
