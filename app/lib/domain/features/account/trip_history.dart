import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';

enum TripOutcome {
  completed('Terminado'),

  cancelled('Cancelado'),

  /// Cancelled after "Llegué": a warning, like a no-show (RN-34).

  cancelledLate('Cancelaste con el conductor esperando'),

  noShow('No te presentaste');

  const TripOutcome(this.label);

  final String label;
}

/// One line of "Mis viajes" (RF-P18).

class TripRecord {
  const TripRecord({
    required this.at,

    required this.pickupName,

    required this.destinationName,

    required this.driverName,

    required this.plate,

    required this.amount,

    required this.payment,

    required this.outcome,

    this.stars,
  });

  final DateTime at;

  final String pickupName;

  final String destinationName;

  final String driverName;

  final String plate;

  /// What the passenger paid; zero when the trip did not happen.

  final double amount;

  final PaymentMethod payment;

  final TripOutcome outcome;

  final int? stars;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),

    'pickupName': pickupName,

    'destinationName': destinationName,

    'driverName': driverName,

    'plate': plate,

    'amount': amount,

    'payment': payment.name,

    'outcome': outcome.name,

    'stars': stars,
  };

  static TripRecord? fromJson(Map<String, dynamic> j) {
    try {
      return TripRecord(
        at: DateTime.parse(j['at'] as String),

        pickupName: j['pickupName'] as String,

        destinationName: j['destinationName'] as String,

        driverName: j['driverName'] as String,

        plate: j['plate'] as String,

        amount: (j['amount'] as num).toDouble(),

        payment: PaymentMethod.values.byName(j['payment'] as String),

        outcome: TripOutcome.values.byName(j['outcome'] as String),

        stars: (j['stars'] as num?)?.toInt(),
      );
    } on Object {
      return null;
    }
  }

  TripRecord withStars(int stars) => TripRecord(
    at: at,

    pickupName: pickupName,

    destinationName: destinationName,

    driverName: driverName,

    plate: plate,

    amount: amount,

    payment: payment,

    outcome: outcome,

    stars: stars,
  );
}
