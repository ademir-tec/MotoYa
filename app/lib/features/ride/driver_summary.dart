import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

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
    this.female = false,
  });

  final String id;
  final String name;
  final DriverRank rank;
  final double rating;
  final int trips;
  final String motorbike;
  final String color;
  final String plate;

  /// Taken from the DNI at registration; used for "Prefiero conductora"
  /// (RN-64).
  final bool female;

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

/// Driver photo placeholder: initials until the verified selfie loads.
class DriverAvatar extends StatelessWidget {
  const DriverAvatar({
    super.key,
    required this.driver,
    this.size = 48,
    this.color = AppColors.surfaceAlt,
  });

  final DriverSummary driver;
  final double size;

  /// Background behind the initials; white on grey screens.
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: color == AppColors.surface
            ? const [BoxShadow(color: Color(0x22000000), blurRadius: 10)]
            : null,
      ),
      child: Text(
        driver.initials,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontSize: size * 0.34),
      ),
    );
  }
}

/// The motorbike plate, drawn like the real one so it is easy to match.
class PlateBox extends StatelessWidget {
  const PlateBox(this.plate, {super.key});

  final String plate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.text, width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        plate,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          letterSpacing: 2,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
