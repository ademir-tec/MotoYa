import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/routing_service.dart';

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
    this.quote,

    String? pickupAddress,

    String? destinationAddress,
  }) : pickupAddress = pickupAddress ?? pickupName,

       destinationAddress = destinationAddress ?? destinationName;

  /// What the passenger calls each end ("Casa").

  final String pickupName;

  final String destinationName;

  /// The exact addresses: the only names the driver sees.

  final String pickupAddress;

  final String destinationAddress;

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
  final ServerQuote? quote;
}

enum SearchStatus { idle, searching, assigned }

/// Search radii and the wait before widening (RN-05).

const searchRadii = [1.5, 2.5, 3.0];

const radiusStep = Duration(seconds: 20);
