import 'dart:async';

import 'package:motoya/domain/features/driver/driver_request_service.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';

/// RN-62: after this many wrong PINs, support is told.

const maxPinTries = 3;

/// A ride the passenger gave to this driver.

class DriverTripStart {
  const DriverTripStart({
    required this.request,

    required this.price,

    this.tripId = '',
  });

  final IncomingRequest request;

  /// The trip on the server; empty in the simulation.

  final String tripId;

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

/// The passenger cancelled before the trip started (RF-P12).

final class PassengerCancelled extends DriverTripEvent {
  const PassengerCancelled(this.reason);

  final String reason;
}

final class WaitTick extends DriverTripEvent {
  const WaitTick(this.waited, this.surcharge);

  final Duration waited;

  final double surcharge;
}

/// The driver's side of an assigned trip (RF-C13, RF-C18, RF-C21).

/// Money always comes from the server; the app never computes what is

/// charged.

/// What the server refused, in its own words for the driver ("Todavía

/// estás a 350 m del punto de recojo").

class DriverTripFailure implements Exception {
  const DriverTripFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class DriverTripService {
  Stream<DriverTripEvent> open(DriverTripStart trip);

  /// "Llegué". The server checks the 100 m (RN-31).

  Future<bool> markArrived(GeoPoint position);

  /// "Inicié viaje" with the passenger's PIN, from [position] (the server

  /// wants the driver at the pickup).

  Future<PinResult> checkPin(String pin, GeoPoint position);

  Future<TripClosing> finishTrip(GeoPoint position);

  /// Where the driver is now, for the passenger's map.

  void updatePosition(GeoPoint position);

  /// The streets of the leg the driver starts ([toPickup], or to the

  /// destination), so the passenger sees the motorbike follow them.

  void publishRoute(List<GeoPoint> points, {required bool toPickup});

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
