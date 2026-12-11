import 'dart:async';

import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';

/// A passenger's request as a nearby driver sees it (RF-C07).
class IncomingRequest {
  const IncomingRequest({
    required this.id,
    required this.passengerName,
    required this.passengerRating,
    required this.pickupName,
    required this.destinationName,
    required this.pickup,
    required this.destination,
    required this.route,
    required this.distanceKm,
    required this.minutes,
    required this.offer,
    required this.payment,
    required this.kmToPickup,
    required this.minutesToPickup,
  });

  final String id;
  final String passengerName;
  final double passengerRating;
  final String pickupName;
  final String destinationName;
  final GeoPoint pickup;
  final GeoPoint destination;
  final List<GeoPoint> route;
  final double distanceKm;
  final int minutes;
  final double offer;
  final PaymentMethod payment;
  final double kmToPickup;
  final int minutesToPickup;
}

/// What the passenger did with the driver's answer.
enum AnswerOutcome { chosen, choseAnother, expired }

/// The outcome and, when chosen, the trip the server opened.
class DriverAnswer {
  const DriverAnswer(this.outcome, {this.tripId = '', this.problem});

  final AnswerOutcome outcome;
  final String tripId;

  /// Why the server did not take the answer (no balance, too far), in
  /// words for the driver.
  final String? problem;
}

/// What reaches an online driver: new requests, and requests that are no
/// longer open (another driver won, the passenger cancelled, or nobody
/// answered in [requestLifetime]).
sealed class RequestEvent {
  const RequestEvent();
}

final class RequestArrived extends RequestEvent {
  const RequestArrived(this.request);

  final IncomingRequest request;
}

final class RequestWithdrawn extends RequestEvent {
  const RequestWithdrawn(this.id);

  final String id;
}

/// A request disappears from the driver's list after this (CU-03, 3a).
const requestLifetime = Duration(seconds: 45);

/// The driver's side of the negotiation (RF-C06 to RF-C08). Several
/// requests can be open at once, so none is lost while the driver reads
/// another.
///
/// [FakeDriverRequestService] invents passengers until Firestore and
/// Cloud Functions exist; swap [driverRequestServiceProvider] then.
abstract interface class DriverRequestService {
  /// Requests near the driver while they are online.
  Stream<RequestEvent> goOnline(GeoPoint position);

  void goOffline();

  /// Accepts the offer (price == offer) or counters it (RN-06) from
  /// [position]. Completes when the passenger decides or the answer
  /// expires (RN-08).
  Future<DriverAnswer> answer(
    IncomingRequest request,
    double price, {
    GeoPoint? position,
  });

  /// The driver let this request go.
  void skip(IncomingRequest request);
}

/// The driver using the app; real data comes from their approved
/// registration (RF-C25).
const fakeMe = DriverSummary(
  id: 'me',
  name: 'Luis Gómez',
  rank: DriverRank.bronze,
  rating: 4.7,
  trips: 85,
  motorbike: 'Honda XR150L',
  color: 'Roja',
  plate: '5520-4C',
);

/// Where the simulated driver waits: two blocks from the Plaza Mayor.
const fakeDriverPosition = GeoPoint(-13.1590, -74.2244);
