import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:motoya/domain/features/account/passenger_standing.dart';
import 'package:motoya/domain/features/account/trip_history.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';

/// A finished or cancelled trip of `trips/{id}` as "Mis viajes" shows it;
/// null for a trip still going on.
TripRecord? tripRecordFrom(Map<String, dynamic> t) {
  final outcome = switch (t['status']) {
    'finished' => TripOutcome.completed,
    'cancelled' when t['cancelledBy'] == 'no_show' => TripOutcome.noShow,
    // After "Llegué", cancelling is a warning like a no-show (RN-34).
    'cancelled'
        when t['cancelledBy'] == 'passenger' && t['arrivedAt'] != null =>
      TripOutcome.cancelledLate,
    'cancelled' => TripOutcome.cancelled,
    _ => null,
  };
  if (outcome == null) return null;
  String place(Object? p) =>
      (p is Map ? p['name'] as String? : null) ?? 'Punto en el mapa';
  final driver = (t['driverName'] as String? ?? '').trim();
  return TripRecord(
    at: (t['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    pickupName: place(t['pickup']),
    destinationName: place(t['destination']),
    // Only the first name (the owner, 30 Sep 2026).
    driverName: driver.isEmpty
        ? 'Conductor'
        : driver.split(RegExp(r'\s+')).first,
    plate: t['plate'] as String? ?? '',
    amount: outcome == TripOutcome.completed
        ? ((t['total'] ?? t['price']) as num? ?? 0).toDouble()
        : 0,
    payment: PaymentMethod.values.firstWhere(
      (p) => p.name == t['payment'],
      orElse: () => PaymentMethod.cash,
    ),
    outcome: outcome,
    stars: (t['passengerStars'] as num?)?.toInt(),
  );
}

/// The standing from the warnings in `sanctions` and the account status.
PassengerStanding standingFrom({
  required Iterable<Map<String, dynamic>> warnings,
  required bool suspended,
  required DateTime now,
}) {
  final expiries = [
    for (final w in warnings)
      if (w['kind'] == 'warning' && w['expiresAt'] is Timestamp)
        (w['expiresAt'] as Timestamp).toDate(),
  ].where((end) => end.isAfter(now)).toList()..sort();
  return PassengerStanding(
    activeWarnings: expiries.length,
    suspended: suspended,
    nextExpiry: expiries.isEmpty ? null : expiries.first,
  );
}
