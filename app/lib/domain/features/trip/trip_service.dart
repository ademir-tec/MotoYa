import 'dart:async';

import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/ride/offer_service.dart';
import 'package:motoya/domain/features/ride/ride_search_controller.dart';

/// Everything fixed when the passenger accepts an offer.

class TripStart {
  const TripStart({
    required this.draft,

    required this.offer,

    required this.pin,

    this.tripId = '',
  });

  final RideDraft draft;

  final DriverOffer offer;

  /// The trip on the server; empty in the simulation.

  final String tripId;

  /// Four-digit code the driver types to start the trip (RN-62).

  final String pin;
}

enum ChatAuthor { passenger, driver, system }

class ChatMessage {
  const ChatMessage(this.author, this.text, {this.automatic = false});

  final ChatAuthor author;

  final String text;

  /// Sent by the app on the driver's behalf, such as "Ya llegué".

  final bool automatic;
}

/// What the server tells the passenger's app during a trip.

sealed class TripEvent {
  const TripEvent();
}

final class DriverMoved extends TripEvent {
  const DriverMoved(this.position, this.progress, this.minutesLeft);

  final GeoPoint position;

  /// 0 to 1 within the current leg (to the pickup, or to the destination).

  final double progress;

  final int minutesLeft;
}

/// The streets the driver will take to the pickup, to draw on the map.

final class DriverRoute extends TripEvent {
  const DriverRoute(this.points);

  final List<GeoPoint> points;
}

/// The driver tapped "Llegué" at the pickup point.

final class DriverArrived extends TripEvent {
  const DriverArrived();
}

final class WaitUpdated extends TripEvent {
  const WaitUpdated(this.waited, this.surcharge);

  final Duration waited;

  final double surcharge;
}

/// The driver typed the right PIN.

final class TripStarted extends TripEvent {
  const TripStarted();
}

final class TripFinished extends TripEvent {
  const TripFinished(this.total);

  /// Agreed fare plus any waiting surcharge, as computed by the server.

  final double total;
}

/// The driver waited [WaitRules.noShowAfter] and cancelled.

final class DriverCancelledNoShow extends TripEvent {
  const DriverCancelledNoShow();
}

/// The driver cancelled before the trip started (RF-C13). It costs the

/// passenger nothing.

final class DriverCancelled extends TripEvent {
  const DriverCancelled(this.reason);

  final String reason;
}

final class MessageReceived extends TripEvent {
  const MessageReceived(this.message);

  final ChatMessage message;
}

/// The motorbike stopped for 7 minutes or left the route by 500 m, so the

/// server asks "¿Todo bien?" (section 4.9).

final class SafetyCheckRequested extends TripEvent {
  const SafetyCheckRequested();
}

/// Follows one trip after the passenger accepted a driver.

///

/// [FakeTripService] simulates the driver until the Firestore and Cloud

/// Functions implementation exists; swap [tripServiceProvider] then. Money

/// (surcharges, penalties, totals) always comes from the server.

abstract interface class TripService {
  Stream<TripEvent> follow(TripStart trip);

  void sendMessage(String text);

  /// The passenger says they are on the motorbike; the driver still has to

  /// type the PIN.

  void notifyBoarded();

  void answerSafetyCheck({required bool fine});

  /// Alerts support with the live location, driver and route (RF-P15).

  void sendSos({required bool automatic});

  /// Cancels the trip with the passenger's [reason] (RF-P12). It never

  /// costs money (RN-34). Null when done; otherwise why the server said no

  /// (the driver started the trip or cancelled it that same moment, or

  /// there is no connection), and the trip goes on as the server says.

  Future<String?> cancel({String? reason});

  void submitReview({required int stars, required String comment});
}

enum ModuleTripServiceLeg { toPickup, waiting, boarding, toDestination, done }
