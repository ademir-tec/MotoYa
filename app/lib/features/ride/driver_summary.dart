import 'package:flutter/material.dart';

/// Driver ranks from section 4.11. Better ranks get requests first and are
/// listed first when prices tie (RN-50 to RN-56).
enum DriverRank {
  gold('Oro', Color(0xFF9A7000), Color(0xFFFBEFC8)),
  silver('Plata', Color(0xFF56616E), Color(0xFFE4E8EC)),
  bronze('Bronce', Color(0xFF94531C), Color(0xFFF4E2D1)),
  newcomer('Nuevo', Color(0xFF0E7A62), Color(0xFFD7F0E8));

  const DriverRank(this.label, this.foreground, this.background);

  final String label;
  final Color foreground;
  final Color background;
}

/// What a passenger sees about a driver in an offer (RN-55). The photo is
/// the verified selfie (RN-74); initials stand in until real photos load.
class DriverSummary {
  const DriverSummary({
    required this.id,
    required this.name,
    required this.rank,
    required this.rating,
    required this.trips,
    required this.motorbike,
    required this.color,
    required this.plate,
  });

  final String id;
  final String name;
  final DriverRank rank;
  final double rating;
  final int trips;
  final String motorbike;
  final String color;
  final String plate;

  String get firstName => name.split(' ').first;
  String get initials => name.split(' ').take(2).map((w) => w[0]).join();
}

class RankBadge extends StatelessWidget {
  const RankBadge(this.rank, {super.key});

  final DriverRank rank;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: rank.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        rank.label,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: rank.foreground),
      ),
    );
  }
}
