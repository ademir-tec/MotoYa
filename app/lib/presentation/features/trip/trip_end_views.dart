import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/features/account/passenger_standing.dart';
import 'package:motoya/domain/features/account/passenger_standing.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/trip/trip_end_views.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/trip/trip_controller.dart';
import 'package:motoya/presentation/shared/widgets/trip_done_header.dart';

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
  int _stars = 0;

  final _picked = <String>{};

  void _setStars(int n) => setState(() {
    // Praise does not fit a bad trip, nor the other way round.

    if ((n >= 4) != (_stars >= 4)) _picked.clear();

    _stars = n;
  });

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
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),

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

                          onPressed: () => _setStars(n),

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

                  if (_stars > 0) ...[
                    const SizedBox(height: 12),

                    Text(
                      _stars >= 4
                          ? '¿Qué te gustó? (opcional)'
                          : '¿Qué puede mejorar? (opcional)',

                      style: text.labelLarge,

                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 8),

                    Wrap(
                      alignment: WrapAlignment.center,

                      spacing: 8,

                      runSpacing: 8,

                      children: [
                        for (final m in reviewMessagesFor(_stars))
                          FilterChip(
                            label: Text(m),

                            selected: _picked.contains(m),

                            // The action orange, never the SOS red.
                            selectedColor: AppColors.actionSoft,

                            checkmarkColor: AppColors.action,

                            side: BorderSide(
                              color: _picked.contains(m)
                                  ? AppColors.action
                                  : AppColors.border,
                            ),

                            labelStyle: TextStyle(
                              color: _picked.contains(m)
                                  ? AppColors.action
                                  : AppColors.text,

                              fontWeight: _picked.contains(m)
                                  ? FontWeight.w600
                                  : null,
                            ),

                            onSelected: (on) => setState(
                              () => on ? _picked.add(m) : _picked.remove(m),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // Always in sight, however many messages show above.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),

              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,

                children: [
                  FilledButton(
                    onPressed: _stars == 0
                        ? null
                        : () => widget.onReview(
                            _stars,

                            // In the order shown, whatever the tapping order.
                            [
                              for (final m in reviewMessagesFor(_stars))
                                if (_picked.contains(m)) m,
                            ].join('. '),
                          ),

                    child: const Text('Enviar reseña'),
                  ),

                  TextButton(
                    onPressed: widget.onSkip,

                    child: const Text('Ahora no'),
                  ),
                ],
              ),
            ),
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
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),

          Text(value, style: style),
        ],
      ),
    );
  }
}
