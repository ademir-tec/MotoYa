import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/driver/registration/driver_application.dart';
import 'package:motoya/composition/runtime.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/shared/widgets/onboarding_scaffold.dart';

/// Entry point of the driver registration (RF-C01 to RF-C05): lists what
/// the driver will need, or leads to the status once it was sent.
class DriverRegistrationIntroScreen extends ConsumerWidget {
  const DriverRegistrationIntroScreen({super.key});

  static const _requirements = [
    (Icons.badge_outlined, 'DNI', 'Foto de ambos lados'),
    (Icons.credit_card, 'Licencia B-IIb', 'Vigente'),
    (Icons.health_and_safety_outlined, 'SOAT', 'Vigente'),
    (
      Icons.description_outlined,
      'Tarjeta de propiedad',
      'A tu nombre (SUNARP)',
    ),
    (Icons.two_wheeler, 'Foto de tu moto', 'Con la placa visible'),
    (Icons.face_outlined, 'Selfie', 'Será tu foto de perfil verificada'),
    (Icons.qr_code_2, 'QR de Yape o Plin', 'Opcional, para cobrar el viaje'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final sent = ref.watch(registrationStatusProvider) != null;
    return OnboardingScaffold(
      step: 3,
      action: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(
            onPressed: () => context.push(
              sent
                  ? '/conductor/registro/estado'
                  : '/conductor/registro/formulario',
            ),
            child: Text(sent ? 'Ver mi registro' : 'Empezar mi registro'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => context.push('/avatar'),
            child: const Text('Mientras tanto, usar como pasajero'),
          ),
          // Development only, until registration and approval exist.
          if (demoMode)
            TextButton(
              onPressed: () => context.go('/conductor'),
              child: const Text('Prueba: entrar como conductor aprobado'),
            ),
        ],
      ),
      children: [
        Text('Regístrate como conductor', style: text.headlineLarge),
        const SizedBox(height: 8),
        Text(
          'Ten a la mano estos documentos. Soporte los revisa y te avisa cuando tu cuenta esté aprobada.',
          style: text.bodyLarge?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 20),
        for (final (icon, title, subtitle) in _requirements)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.action),
            ),
            title: Text(
              title,
              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(subtitle, style: text.bodySmall),
          ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.positive.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Mes de lanzamiento: no pagas comisión ni necesitas recargar saldo.',
            style: text.bodyMedium?.copyWith(
              color: AppColors.positive,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
