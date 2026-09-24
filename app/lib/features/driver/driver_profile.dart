import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../passenger/passenger_home_controller.dart';
import '../ride/driver_summary.dart';

/// Rank requirements from section 4.11. The server computes the rank every
/// Monday (RN-51); the app only explains it.
class RankRequirement {
  const RankRequirement({
    required this.rank,
    required this.trips,
    required this.rating,
    required this.maxCancelPercent,
  });

  final DriverRank rank;
  final int trips;
  final double rating;
  final int maxCancelPercent;
}

const rankRequirements = [
  RankRequirement(
    rank: DriverRank.bronze,
    trips: 20,
    rating: 4.3,
    maxCancelPercent: 15,
  ),
  RankRequirement(
    rank: DriverRank.silver,
    trips: 100,
    rating: 4.6,
    maxCancelPercent: 10,
  ),
  RankRequirement(
    rank: DriverRank.gold,
    trips: 300,
    rating: 4.8,
    maxCancelPercent: 5,
  ),
];

/// The driver's numbers as the last weekly recalculation saw them.
class DriverStats {
  const DriverStats({
    required this.trips,
    required this.rating,
    required this.cancelPercent,
  });

  final int trips;
  final double rating;
  final int cancelPercent;
}

/// RN-54: "Te faltan 15 viajes y subir tu calificación de 4.5 a 4.6 para
/// Plata". Null for Oro, the top rank.
({DriverRank next, String missing, double progress})? nextRankFor(
  DriverRank current,
  DriverStats stats,
) {
  final order = [
    DriverRank.newcomer,
    DriverRank.bronze,
    DriverRank.silver,
    DriverRank.gold,
  ];
  final index = order.indexOf(current);
  if (index == order.length - 1) return null;
  final next = order[index + 1];
  final req = rankRequirements.firstWhere((r) => r.rank == next);
  final gaps = [
    if (stats.trips < req.trips) '${req.trips - stats.trips} viajes',
    if (stats.rating < req.rating)
      'subir tu calificación de ${stats.rating.toStringAsFixed(1)} a '
          '${req.rating.toStringAsFixed(1)}',
    if (stats.cancelPercent > req.maxCancelPercent)
      'bajar tus cancelaciones de ${stats.cancelPercent}% a '
          '${req.maxCancelPercent}%',
  ];
  final missing = gaps.isEmpty
      ? 'Ya cumples todo; subirás a ${next.label} el lunes'
      // "Te faltan 15 viajes…", but "Te falta subir tu calificación…".
      : '${gaps.first.endsWith('viajes') ? 'Te faltan' : 'Te falta'} '
            '${_joinSpanish(gaps)} para ${next.label}';
  return (
    next: next,
    missing: missing,
    progress: (stats.trips / req.trips).clamp(0.0, 1.0),
  );
}

String _joinSpanish(List<String> items) => items.length == 1
    ? items.first
    : '${items.sublist(0, items.length - 1).join(', ')} y ${items.last}';

/// Documents approved at registration (RF-C03). Expiry dates drive the
/// 30- and 7-day reminders (RF-C16).
class DriverDocuments {
  const DriverDocuments({
    required this.soatExpires,
    required this.licenseClass,
    required this.licenseExpires,
    required this.hasRecord,
    required this.passengerHelmet,
    required this.year,
  });

  final DateTime soatExpires;
  final String licenseClass;
  final DateTime licenseExpires;

  /// Optional police record certificate.
  final bool hasRecord;

  /// Carries a helmet for the passenger (RF-C02).
  final bool passengerHelmet;
  final int year;
}

/// Read from the approved registration in Firestore later.
final driverStatsProvider = Provider<DriverStats>(
  (ref) => const DriverStats(trips: 85, rating: 4.7, cancelPercent: 8),
);

final driverDocumentsProvider = Provider<DriverDocuments>(
  (ref) => DriverDocuments(
    soatExpires: DateTime(2027, 1, 15),
    licenseClass: 'B-IIb',
    licenseExpires: DateTime(2029, 6, 30),
    hasRecord: true,
    passengerHelmet: true,
    year: 2022,
  ),
);

/// One finished trip in today's earnings (RF-C15).
typedef Earning = ({double amount, PaymentMethod payment});

/// What the driver collected today; the server keeps the real ledger.
class DriverEarningsController extends Notifier<List<Earning>> {
  @override
  List<Earning> build() => const [];

  void add(double amount, PaymentMethod payment) =>
      state = [...state, (amount: amount, payment: payment)];
}

final driverEarningsProvider =
    NotifierProvider<DriverEarningsController, List<Earning>>(
      DriverEarningsController.new,
    );
