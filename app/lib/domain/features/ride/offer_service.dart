import 'dart:async';

import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';
import 'package:motoya/domain/features/places/routing_service.dart';

class RideRequest {
  const RideRequest({
    required this.recommended,
    required this.offer,
    this.pickupName = '',
    this.destinationName = '',
    this.pickup,
    this.destination,
    this.distanceKm = 0,
    this.payment = PaymentMethod.cash,
    this.quote,
  });

  final double recommended;
  final double offer;

  /// Where, how far and how: the server recomputes the fare from these.
  final String pickupName;
  final String destinationName;
  final GeoPoint? pickup;
  final GeoPoint? destination;
  final double distanceKm;
  final PaymentMethod payment;
  final ServerQuote? quote;
}

/// Why the server refused a step, in words for the passenger.
class RideFailure implements Exception {
  const RideFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The trip the passenger just took, with the PIN only they know (RN-62).
class AcceptedRide {
  const AcceptedRide({required this.tripId, required this.pin});

  final String tripId;
  final String pin;
}

class DriverOffer {
  const DriverOffer({
    required this.driver,
    required this.price,
    required this.etaMinutes,
  });

  final DriverSummary driver;
  final double price;
  final int etaMinutes;
}

/// Sends a ride request to nearby drivers and streams their answers
/// (RN-05 to RN-09). An answer for a driver replaces their previous one.
///
/// [FakeOfferService] simulates drivers until the Firestore implementation
/// exists; swap [offerServiceProvider] then.
abstract interface class OfferService {
  Stream<DriverOffer> request(RideRequest request);

  /// The passenger raised or lowered the offer and sent it again (RN-07).
  void updatePassengerOffer(double offer);

  /// Takes [offer]: the trip opens with its PIN. Throws when the offer is
  /// gone (the driver took another trip, or the price changed).
  Future<AcceptedRide> accept(DriverOffer offer);

  /// Stops the request; [reason] when the passenger cancels it (RF-P12).
  void cancel({String? reason});
}
