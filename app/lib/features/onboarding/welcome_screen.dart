import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/widgets/brand_logo.dart';
import '../../shared/widgets/onboarding_scaffold.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return OnboardingScaffold(
      showBack: false,
      showLogo: false,
      action: FilledButton(
        onPressed: () => context.push('/modo'),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Empezar'),
            SizedBox(width: 8),
            Icon(Icons.arrow_forward, size: 20),
          ],
        ),
      ),
      children: [
        const Center(child: _LocationChip()),
        const SizedBox(height: 28),
        const Center(child: BrandLogo(size: 112)),
        const SizedBox(height: 20),
        Text('MotoYa', textAlign: TextAlign.center, style: text.displaySmall),
        const SizedBox(height: 28),
        Text(
          'Tu moto, al precio que acuerdes',
          textAlign: TextAlign.center,
          style: text.headlineMedium,
        ),
        const SizedBox(height: 12),
        Text(
          'Viajes rápidos en moto lineal. Tú propones la tarifa y pagas directo al conductor con Yape, Plin o efectivo.',
          textAlign: TextAlign.center,
          style: text.bodyLarge?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 32),
        const Row(
          children: [
            Expanded(
              child: _Feature(
                icon: Icons.two_wheeler,
                label: 'Motos cerca de ti',
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: _Feature(
                icon: Icons.sell_outlined,
                label: 'Tú pones el precio',
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: _Feature(
                icon: Icons.verified_user_outlined,
                label: 'Conductores verificados',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _LocationChip extends StatelessWidget {
  const _LocationChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.location_on, size: 16, color: AppColors.action),
          const SizedBox(width: 4),
          Text(
            'Huamanga · Ayacucho',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.action),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}
