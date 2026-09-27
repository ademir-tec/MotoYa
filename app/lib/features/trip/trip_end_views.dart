import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/widgets/trip_done_header.dart';
import '../account/passenger_standing.dart';
import '../fare/fare_rules.dart';
import '../passenger/passenger_home_controller.dart';
import 'trip_controller.dart';

/// Arrival: what to pay, how, and the review (RF-P16, RF-P17).
class TripFinishedView extends StatefulWidget {
  const TripFinishedView({
    super.key,
    required this.state,
    required this.onReview,
    required this.onSkip,
  });

  final TripState state;
  final void Function(int stars, String comment) onReview;
  final VoidCallback onSkip;

  @override
  State<TripFinishedView> createState() => _TripFinishedViewState();
}

class _TripFinishedViewState extends State<TripFinishedView> {
  final _comment = TextEditingController();
  int _stars = 0;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = widget.state;
    final trip = s.trip!;
    final driver = trip.offer.driver;
    final payment = trip.draft.payment;
    final total = formatSoles(s.total);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
          children: [
            TripDoneHeader(
              title: '¡Llegaste!',
              subtitle: trip.draft.destinationName,
            ),
            const SizedBox(height: 20),
            _AmountRow('Tarifa acordada', formatSoles(trip.offer.price)),
            if (s.surcharge > 0)
              _AmountRow('Recargo por espera', formatSoles(s.surcharge)),
            const Divider(height: 20),
            _AmountRow('Total a pagar', total, strong: true),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.notice,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.noticeBorder),
              ),
              child: Text(
                payment == PaymentMethod.cash
                    ? 'Paga $total en efectivo a ${driver.firstName}.'
                    : 'Paga $total por ${payment.label} a ${driver.firstName}. '
                          'El pago va directo a su número, no pasa por MotoYa.',
                style: text.bodyMedium,
              ),
            ),
            const SizedBox(height: 28),
            Text(
              '¿Cómo fue tu viaje con ${driver.firstName}?',
              style: text.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var n = 1; n <= 5; n++)
                  IconButton(
                    tooltip: '$n ${n == 1 ? 'estrella' : 'estrellas'}',
                    iconSize: 40,
                    onPressed: () => setState(() => _stars = n),
                    icon: Icon(
                      n <= _stars
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: n <= _stars
                          ? AppColors.action
                          : AppColors.textMuted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _comment,
              maxLines: 3,
              maxLength: 300,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Reseña (opcional)',
                hintText: 'Cuéntanos sobre el conductor y la moto',
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _stars == 0
                  ? null
                  : () => widget.onReview(_stars, _comment.text),
              child: const Text('Enviar reseña'),
            ),
            const SizedBox(height: 4),
            TextButton(onPressed: widget.onSkip, child: const Text('Ahora no')),
          ],
        ),
      ),
    );
  }
}

/// The driver waited [WaitRules.noShowAfter] and cancelled: a warning,
/// or the suspension at the third time (RN-35).
class NoShowView extends ConsumerWidget {
  const NoShowView({super.key, required this.state, required this.onDone});

  final TripState state;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final name = state.trip!.offer.driver.firstName;
    final standing = ref.watch(passengerStandingProvider);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Text(
                '$name canceló el viaje',
                style: text.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Te esperó ${WaitRules.noShowAfter.inMinutes} minutos y no te '
                'presentaste.',
                style: text.bodyLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: standing.suspended
                      ? AppColors.sos.withValues(alpha: 0.08)
                      : AppColors.notice,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: standing.suspended
                        ? AppColors.sos
                        : AppColors.noticeBorder,
                  ),
                ),
                child: Text(
                  warningMessage(standing),
                  style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                  textAlign: TextAlign.center,
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: onDone,
                child: const Text('Volver al inicio'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final style = strong ? text.titleLarge : text.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label, style: style),
          const Spacer(),
          Text(value, style: style),
        ],
      ),
    );
  }
}
