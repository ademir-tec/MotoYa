import 'package:flutter/material.dart';
import 'package:motoya/domain/features/account/emergency_contacts.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';
import 'package:motoya/domain/features/trip/safety_panels.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/trip/trip_links.dart';

/// Dims the screen and shows [child] as a centered card. Used instead of a

/// dialog so the panel follows the trip state (it can open by itself).

class TripOverlay extends StatelessWidget {
  const TripOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,

      children: [
        const ModalBarrier(color: Color(0x8A000000), dismissible: false),

        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),

              child: Material(
                color: AppColors.surface,

                borderRadius: BorderRadius.circular(20),

                child: Padding(padding: const EdgeInsets.all(20), child: child),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "¿Todo bien?": no agent calls; if nobody answers, the SOS goes off.

class SafetyCheckPanel extends StatelessWidget {
  const SafetyCheckPanel({
    super.key,

    required this.secondsLeft,

    required this.onFine,

    required this.onHelp,
  });

  final int secondsLeft;

  final VoidCallback onFine;

  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,

      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        Text('¿Todo bien?', style: text.headlineSmall),

        const SizedBox(height: 8),

        Text(
          'Tu moto está detenida hace más de 7 minutos. '
          'Si no respondes, activaremos el SOS en $secondsLeft s.',

          style: text.bodyMedium,
        ),

        const SizedBox(height: 20),

        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.positive),

          onPressed: onFine,

          child: const Text('Estoy bien'),
        ),

        const SizedBox(height: 10),

        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.sos,

            side: const BorderSide(color: AppColors.sos, width: 1.5),
          ),

          onPressed: onHelp,

          child: const Text('Necesito ayuda'),
        ),
      ],
    );
  }
}

class SosPanel extends StatelessWidget {
  const SosPanel({
    super.key,

    required this.automatic,

    required this.driver,

    required this.contacts,

    required this.onClose,
  });

  final bool automatic;

  final DriverSummary driver;

  final List<EmergencyContact> contacts;

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,

      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        Text(
          automatic ? 'SOS activado automáticamente' : 'Emergencia',

          style: text.headlineSmall?.copyWith(color: AppColors.sos),
        ),

        const SizedBox(height: 8),

        Text(
          '${automatic ? 'No respondiste al aviso "¿Todo bien?". ' : ''}'
          'Soporte de MotoYa recibió tu ubicación en vivo, la ruta y los '
          'datos del conductor (${driver.firstName}, placa ${driver.plate}).'
          '${contacts.isEmpty ? '' : ' También les avisamos por SMS a tus contactos de emergencia.'}',

          style: text.bodyMedium,
        ),

        const SizedBox(height: 16),

        for (final (name, number) in [
          ...emergencyNumbers,

          for (final c in contacts) ('Mi contacto: ${c.name}', c.phone),
        ]) ...[
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),

            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),

              borderRadius: BorderRadius.circular(12),
            ),

            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Text(
                        name,

                        style: text.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),

                      Text(formatPhone(number), style: text.titleLarge),
                    ],
                  ),
                ),

                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.sos,

                    minimumSize: const Size(0, 48),
                  ),

                  onPressed: () => callNumber(context, number),

                  icon: const Icon(Icons.call),

                  label: const Text('Llamar'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),
        ],

        const SizedBox(height: 8),

        OutlinedButton(onPressed: onClose, child: const Text('Cerrar')),
      ],
    );
  }
}
