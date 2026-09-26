import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../passenger/passenger_home_controller.dart';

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

/// Newest first. In memory until trips are read from Firestore.
class TripHistoryController extends Notifier<List<TripRecord>> {
  @override
  List<TripRecord> build() => const [];

  void add(TripRecord record) => state = [record, ...state];

  void rateLatest(int stars) {
    if (state.isEmpty) return;
    state = [state.first.withStars(stars), ...state.skip(1)];
  }
}

final tripHistoryProvider =
    NotifierProvider<TripHistoryController, List<TripRecord>>(
      TripHistoryController.new,
    );
