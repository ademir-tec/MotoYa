import 'package:motoya/config/runtime.dart' show liveServerEnabled;
import 'package:flutter/material.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

extension DriverRankAppearance on DriverRank {
  Color get foreground => switch (this) {
    DriverRank.gold => const Color(0xFF9A7000),

    DriverRank.silver => const Color(0xFF56616E),

    DriverRank.bronze => const Color(0xFF94531C),

    DriverRank.newcomer => AppColors.positive,
  };

  Color get background => switch (this) {
    DriverRank.gold => const Color(0xFFFBEFC8),

    DriverRank.silver => const Color(0xFFE4E8EC),

    DriverRank.bronze => const Color(0xFFF4E2D1),

    DriverRank.newcomer => AppColors.positiveSoft,
  };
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

      child: !liveServerEnabled && driver.id == 'me'
          ? ClipOval(
              child: Image.asset(
                'assets/demo/driver_luis.png',
                width: size,
                height: size,
                fit: BoxFit.cover,
                cacheWidth: (size * 3).round(),
                semanticLabel: 'Foto ficticia del conductor de demostración',
                errorBuilder: (context, error, stackTrace) =>
                    Center(child: _initials(context)),
              ),
            )
          : _initials(context),
    );
  }

  Widget _initials(BuildContext context) => Text(
    driver.initials,
    style: Theme.of(context).textTheme.titleLarge
        ?.copyWith(fontSize: size * 0.34),
  );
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
