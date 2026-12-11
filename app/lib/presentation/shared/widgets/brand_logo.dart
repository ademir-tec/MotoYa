import 'package:flutter/material.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';

/// The MotoYa symbol (pin and rider) on a white rounded square, for app
/// bars and the map header. Source: assets/brand, made from the logo.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'MotoYa',
      image: true,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.1),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(color: AppColors.border),
        ),
        child: Image.asset(
          'assets/brand/logo_mark.png',
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// The full logo with the "Motoya" wordmark, for the welcome screen.
class BrandLogoFull extends StatelessWidget {
  const BrandLogoFull({super.key, this.height = 180});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'MotoYa',
      image: true,
      child: Image.asset(
        'assets/brand/logo_full.png',
        height: height,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      ),
    );
  }
}
