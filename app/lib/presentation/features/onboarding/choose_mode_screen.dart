import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/domain/features/onboarding/onboarding_controller.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/shared/widgets/onboarding_scaffold.dart';

/// RF-A01: on first launch the person chooses passenger or driver.
class ChooseModeScreen extends ConsumerWidget {
  const ChooseModeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(onboardingProvider.select((s) => s.mode));
    final controller = ref.read(onboardingProvider.notifier);
    final text = Theme.of(context).textTheme;

    return OnboardingScaffold(
      step: 1,
      action: FilledButton(
        onPressed: () => context.push('/celular'),
        child: Text(
          mode == AppMode.passenger
              ? 'Continuar como pasajero'
              : 'Continuar como conductor',
        ),
      ),
      children: [
        Text('¿Cómo quieres usar MotoYa?', style: text.headlineLarge),
        const SizedBox(height: 8),
        Text(
          'Elige una opción para empezar.',
          style: text.bodyLarge?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 24),
        _ModeCard(
          selected: mode == AppMode.passenger,
          icon: Icons.person_outline,
          title: 'Quiero viajar',
          description:
              'Propón tu tarifa, viaja en minutos y paga directo al conductor.',
          tags: const ['Motos cerca de ti', 'Tú pones el precio'],
          onTap: () => controller.chooseMode(AppMode.passenger),
        ),
        const SizedBox(height: 14),
        _ModeCard(
          selected: mode == AppMode.driver,
          icon: Icons.two_wheeler,
          title: 'Quiero trabajar como conductor',
          description:
              'Gana dinero con tu moto lineal, en tus propios horarios.',
          tags: const ['Sin comisión el primer mes', 'Tus horarios'],
          onTap: () => controller.chooseMode(AppMode.driver),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.swap_horiz, size: 18, color: AppColors.textMuted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Podrás cambiar de modo después desde tu perfil',
                style: text.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.description,
    required this.tags,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String description;
  final List<String> tags;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? AppColors.actionSoft : AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.action : AppColors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(icon, color: AppColors.action, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(child: Text(title, style: text.headlineSmall)),
                      Icon(
                        selected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: selected ? AppColors.action : AppColors.border,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    description,
                    style: text.bodyMedium?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final tag in tags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(tag, style: text.labelMedium),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
