import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/ride/ride_search_controller.dart';
import 'package:motoya/composition/features/trip/trip_controller.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/ride/offer_service.dart';
import 'package:motoya/domain/features/ride/ride_search_controller.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/fare/offer_stepper.dart';
import 'package:motoya/presentation/features/ride/driver_summary.dart';
import 'package:motoya/presentation/shared/widgets/cancel_reason_sheet.dart';

/// Waiting for drivers' answers (RF-P09 to RF-P12, RN-05 to RN-09, RN-68).

class RideSearchScreen extends ConsumerWidget {
  const RideSearchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(rideSearchProvider.select((s) => s.status), (_, status) {
      if (status != SearchStatus.assigned) return;

      final s = ref.read(rideSearchProvider);

      ref
          .read(tripProvider.notifier)
          .start(
            TripStart(
              draft: s.draft!,

              offer: s.accepted!,

              pin: s.pin!,

              tripId: s.tripId ?? '',
            ),
          );

      context.go('/pasajero/viaje');
    });

    final s = ref.watch(rideSearchProvider);

    final controller = ref.read(rideSearchProvider.notifier);

    final draft = s.draft;

    final text = Theme.of(context).textTheme;

    void leave() {
      controller.cancel();

      context.go('/pasajero');
    }

    Future<void> askCancel() async {
      final reason = await showCancelReasonSheet(
        context,

        title: '¿Por qué cancelas la búsqueda?',

        reasons: searchCancelReasons,

        confirmLabel: 'Cancelar búsqueda',

        keepLabel: 'Seguir buscando',
      );

      if (reason == null || !context.mounted) return;

      controller.cancel(reason: reason);

      context.go('/pasajero');
    }

    if (draft == null) {
      return Scaffold(
        body: Center(
          child: TextButton(
            onPressed: leave,

            child: const Text('Volver al inicio'),
          ),
        ),
      );
    }

    final accepted = s.acceptedOffers;

    final counters = s.counterOffers;

    return PopScope(
      canPop: false,

      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) askCancel();
      },

      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,

          title: const Text('Buscando moto'),

          actions: [
            IconButton(
              icon: const Icon(Icons.close),

              tooltip: 'Cancelar búsqueda',

              onPressed: askCancel,
            ),
          ],
        ),

        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),

          children: [
            _SearchingBanner(
              radiusKm: s.radiusKm,

              widened: s.radiusIndex > 0,

              noDrivers: s.noDrivers,

              failure: s.failure,
            ),

            const SizedBox(height: 12),

            Text(
              '${draft.pickupName} → ${draft.destinationName} · '
              '${draft.distanceKm.toStringAsFixed(1)} km · ${draft.payment.label}'
              '${draft.rider == null ? '' : ' · viaja ${draft.rider!.firstName}'}',

              style: text.bodySmall,

              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 16),

            OfferStepper(
              offer: s.offer,

              recommended: draft.recommended,
              bounds: draft.quote == null
                  ? null
                  : (min: draft.quote!.min, max: draft.quote!.max),

              isNight: FareRules.isNight(DateTime.now()),

              onChange: controller.changeOffer,

              onSet: controller.setOffer,
            ),

            if (s.offerChanged) ...[
              const SizedBox(height: 12),

              OutlinedButton(
                onPressed: controller.resendOffer,

                child: Text('Enviar nueva oferta de ${formatSoles(s.offer)}'),
              ),
            ],

            const SizedBox(height: 24),

            if (accepted.isEmpty && counters.isEmpty && !s.noDrivers)
              Text(
                'Las ofertas aparecerán aquí. Primero verás a los conductores que acepten tu precio.',

                textAlign: TextAlign.center,

                style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
              ),

            if (accepted.isNotEmpty) ...[
              Text(
                accepted.length == 1
                    ? '¡Un conductor aceptó tu oferta!'
                    : '¡${accepted.length} conductores aceptaron tu oferta!',

                style: text.headlineSmall?.copyWith(color: AppColors.action),
              ),

              const SizedBox(height: 10),

              for (final o in accepted) ...[
                _AcceptedOfferCard(
                  offer: o,

                  onAccept: () => controller.accept(o.driver.id),

                  onReject: () => controller.reject(o.driver.id),
                ),

                const SizedBox(height: 10),
              ],
            ],

            if (counters.isNotEmpty) ...[
              const SizedBox(height: 8),

              Text(
                'Contraofertas: piden más que tu oferta',

                style: text.labelMedium?.copyWith(color: AppColors.textMuted),
              ),

              const SizedBox(height: 8),

              for (final o in counters) ...[
                _CounterOfferCard(
                  offer: o,

                  extra: o.price - s.sentOffer,

                  onAccept: () => controller.accept(o.driver.id),

                  onReject: () => controller.reject(o.driver.id),
                ),

                const SizedBox(height: 8),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SearchingBanner extends StatelessWidget {
  const _SearchingBanner({
    required this.radiusKm,

    required this.widened,

    required this.noDrivers,

    this.failure,
  });

  final double radiusKm;

  final bool widened;

  final bool noDrivers;

  final String? failure;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final failure = this.failure;

    if (failure != null) return _Notice(text: failure);

    if (noDrivers) {
      return _Notice(
        text: 'No hay motos disponibles cerca. Sube tu oferta o vuelve a intentar en unos minutos.',
      );
    }

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,

          children: [
            const SizedBox(
              width: 18,

              height: 18,

              child: CircularProgressIndicator(
                strokeWidth: 2.5,

                color: AppColors.action,
              ),
            ),

            const SizedBox(width: 10),

            Flexible(
              child: Text(
                'Buscando motos a '
                '${radiusKm.toStringAsFixed(1)} km o menos',

                style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),

        if (widened) ...[
          const SizedBox(height: 10),

          _Notice(
            text:
                'Nadie respondió en 20 segundos: ampliamos la búsqueda a ${radiusKm.toStringAsFixed(1)} km.',
          ),
        ],
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: AppColors.notice,

        borderRadius: BorderRadius.circular(12),

        border: Border.all(color: AppColors.noticeBorder),
      ),

      child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
    );
  }
}

class _AcceptedOfferCard extends StatelessWidget {
  const _AcceptedOfferCard({
    required this.offer,

    required this.onAccept,

    required this.onReject,
  });

  final DriverOffer offer;

  final VoidCallback onAccept;

  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final d = offer.driver;

    return Container(
      padding: const EdgeInsets.all(16),

      decoration: BoxDecoration(
        color: AppColors.actionSoft,

        borderRadius: BorderRadius.circular(16),

        border: Border.all(color: AppColors.action, width: 2),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              DriverAvatar(driver: d, size: 52),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Wrap(
                      spacing: 6,

                      crossAxisAlignment: WrapCrossAlignment.center,

                      children: [
                        Text(d.firstName, style: text.titleLarge),

                        RankBadge(d.rank),
                      ],
                    ),

                    const SizedBox(height: 2),

                    Text(
                      '★ ${d.rating} · ${d.trips} viajes',

                      style: text.bodySmall,
                    ),

                    Text(
                      '${d.motorbike} ${d.color.toLowerCase()} · llega en ${offer.etaMinutes} min',

                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),

              Text(
                formatSoles(offer.price),

                style: text.headlineMedium?.copyWith(color: AppColors.action),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Row(
            children: [
              TextButton(onPressed: onReject, child: const Text('Rechazar')),

              const SizedBox(width: 8),

              Expanded(
                child: FilledButton(
                  onPressed: onAccept,

                  child: Text('Aceptar a ${d.firstName}'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CounterOfferCard extends StatelessWidget {
  const _CounterOfferCard({
    required this.offer,

    required this.extra,

    required this.onAccept,

    required this.onReject,
  });

  final DriverOffer offer;

  final double extra;

  final VoidCallback onAccept;

  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final d = offer.driver;

    return Container(
      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: AppColors.surface,

        borderRadius: BorderRadius.circular(14),

        border: Border.all(color: AppColors.border),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          Row(
            children: [
              DriverAvatar(driver: d, size: 40),

              const SizedBox(width: 10),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Wrap(
                      spacing: 6,

                      crossAxisAlignment: WrapCrossAlignment.center,

                      children: [
                        Text(
                          d.firstName,

                          style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        RankBadge(d.rank),
                      ],
                    ),

                    Text(
                      '★ ${d.rating} · ${d.motorbike} · llega en ${offer.etaMinutes} min',

                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),

              Column(
                crossAxisAlignment: CrossAxisAlignment.end,

                children: [
                  Text(formatSoles(offer.price), style: text.titleLarge),

                  Container(
                    margin: const EdgeInsets.only(top: 2),

                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,

                      vertical: 1,
                    ),

                    decoration: BoxDecoration(
                      color: AppColors.notice,

                      borderRadius: BorderRadius.circular(999),
                    ),

                    child: Text(
                      '+${formatSoles(extra)}',

                      style: text.labelMedium,
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 8),

          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(onPressed: onReject, child: const Text('Rechazar')),

              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),

                onPressed: onAccept,

                child: Text('Aceptar ${formatSoles(offer.price)}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
