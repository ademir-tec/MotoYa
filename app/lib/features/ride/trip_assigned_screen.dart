import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../fare/fare_rules.dart';
import '../passenger/passenger_home_controller.dart';
import 'driver_summary.dart';
import 'ride_search_controller.dart';

/// The passenger accepted an offer; the driver is on the way.
/// Live tracking, chat and SOS come in the next step (RF-P13 to RF-P15).
class TripAssignedScreen extends ConsumerWidget {
  const TripAssignedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(rideSearchProvider);
    final offer = s.accepted;
    final draft = s.draft;
    final text = Theme.of(context).textTheme;

    void backHome() {
      ref.read(rideSearchProvider.notifier).cancel();
      context.go('/pasajero');
    }

    if (offer == null || draft == null) {
      return Scaffold(
        body: Center(
          child: TextButton(
            onPressed: backHome,
            child: const Text('Volver al inicio'),
          ),
        ),
      );
    }
    final d = offer.driver;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Tu moto va en camino'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Text(d.initials, style: text.headlineSmall),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(d.name, style: text.titleLarge),
                          RankBadge(d.rank),
                        ],
                      ),
                      Text(
                        '★ ${d.rating} · ${d.motorbike} · ${d.color}',
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          border: Border.all(color: AppColors.text, width: 2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          d.plate,
                          style: text.titleLarge?.copyWith(
                            letterSpacing: 2,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Llega en unos ${offer.etaMinutes} minutos',
            style: text.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.text, width: 1.5),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('PIN del viaje', style: text.labelMedium),
                      Text(
                        'Díselo al conductor al subir',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  s.pin!,
                  style: text.displaySmall?.copyWith(letterSpacing: 6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Row(label: 'Tarifa acordada', value: formatSoles(offer.price)),
          _Row(
            label: 'Pago',
            value: '${draft.payment.label}, directo a ${d.firstName}',
          ),
          _Row(label: 'Destino', value: draft.destinationName),
          const SizedBox(height: 16),
          Text(
            'El mapa en vivo, el chat con el conductor y el botón SOS llegan en el siguiente paso.',
            textAlign: TextAlign.center,
            style: text.bodySmall,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          // Cancelling before the driver arrives has no penalty (RN-34).
          child: OutlinedButton(
            onPressed: backHome,
            child: const Text('Cancelar viaje (sin penalidad)'),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(
            label,
            style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
