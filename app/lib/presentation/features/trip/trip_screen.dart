import 'package:motoya/domain/demo_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/account/emergency_contacts.dart';
import 'package:motoya/composition/features/account/passenger_standing.dart';
import 'package:motoya/composition/features/ride/ride_search_controller.dart';
import 'package:motoya/composition/features/trip/trip_controller.dart';
import 'package:motoya/composition/features/trip/trip_service.dart';
import 'package:motoya/composition/runtime.dart';
import 'package:motoya/domain/features/account/passenger_standing.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/ride/driver_summary.dart';
import 'package:motoya/domain/features/trip/trip_controller.dart';
import 'package:motoya/domain/features/trip/trip_links.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/passenger/huamanga_map.dart';
import 'package:motoya/presentation/features/ride/driver_summary.dart';
import 'package:motoya/presentation/features/trip/safety_panels.dart';
import 'package:motoya/presentation/features/trip/share_trip_sheet.dart';
import 'package:motoya/presentation/features/trip/trip_chat_sheet.dart';
import 'package:motoya/presentation/features/trip/trip_controller.dart';
import 'package:motoya/presentation/features/trip/trip_end_views.dart';
import 'package:motoya/presentation/features/trip/trip_links.dart';
import 'package:motoya/presentation/shared/widgets/cancel_reason_sheet.dart';

/// The passenger's trip from the accepted offer to the review

/// (RF-P13 to RF-P17).

class TripScreen extends ConsumerWidget {
  const TripScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(tripProvider);

    final controller = ref.read(tripProvider.notifier);

    void leave({String? message}) {
      final messenger = ScaffoldMessenger.of(context);

      controller.reset();

      ref.read(rideSearchProvider.notifier).cancel();

      context.go('/pasajero');

      if (message != null) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    }

    switch (s.phase) {
      case TripPhase.none:
        return Scaffold(
          body: Center(
            child: TextButton(
              onPressed: leave,

              child: const Text('Volver al inicio'),
            ),
          ),
        );

      case TripPhase.finished:
        return TripFinishedView(
          state: s,

          onReview: (stars, comment) {
            controller.submitReview(stars: stars, comment: comment);

            leave(message: 'Gracias. Tu reseña ayuda a otros pasajeros.');
          },

          onSkip: leave,
        );

      case TripPhase.noShow:
        return NoShowView(state: s, onDone: leave);

      case TripPhase.driverCancelled:
        return _DriverCancelledView(state: s, onDone: leave);

      case TripPhase.enRoute:
      case TripPhase.waiting:
      case TripPhase.onTrip:
        return _LiveTrip(state: s, onLeave: leave);
    }
  }
}

class _LiveTrip extends ConsumerWidget {
  const _LiveTrip({required this.state, required this.onLeave});

  final TripState state;

  final void Function({String? message}) onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;

    final trip = s.trip!;

    final draft = trip.draft;

    final driver = trip.offer.driver;

    final controller = ref.read(tripProvider.notifier);

    // On the way to the pickup, the driver's streets; then the trip's.

    // What the motorbike already rode disappears behind it.

    final fullRoute = s.phase == TripPhase.enRoute && s.approachRoute.length > 1
        ? s.approachRoute
        : draft.route;

    final at = s.driverPosition;

    final moving = s.phase == TripPhase.enRoute || s.phase == TripPhase.onTrip;

    final route = moving && at != null ? pathAhead(fullRoute, at) : fullRoute;

    final frame = switch (s.phase) {
      TripPhase.enRoute => [
        s.approachStart ?? draft.pickup,

        ...s.approachRoute,

        draft.pickup,
      ],

      TripPhase.waiting => [draft.pickup],

      _ => [draft.pickup, draft.destination],
    };

    return PopScope(
      canPop: false,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(
          builder: (context, constraints) => Stack(
            fit: StackFit.expand,
            children: [
              Column(
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        HuamangaMap(
                          pickup: draft.pickup,
                          destination: draft.destination,
                          route: route,
                          mover: s.driverPosition,
                          moverOnBoard: s.phase == TripPhase.onTrip,
                          frame: frame,
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          child: SafeArea(
                            bottom: false,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.sos,
                                  minimumSize: const Size(96, 52),
                                ),
                                onPressed: controller.sos,
                                icon: const Icon(Icons.sos),
                                label: const Text('SOS'),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight * 0.68,
                    ),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                        boxShadow: [
                          BoxShadow(color: Color(0x1A000000), blurRadius: 16),
                        ],
                      ),
                      child: SafeArea(
                        top: false,
                        child: _TripSheet(state: s, onLeave: onLeave),
                      ),
                    ),
                  ),
                ],
              ),
              if (s.safetyCheckSecondsLeft case final seconds?)
                TripOverlay(
                  child: SafetyCheckPanel(
                    secondsLeft: seconds,
                    onFine: () => controller.answerSafetyCheck(fine: true),
                    onHelp: () => controller.answerSafetyCheck(fine: false),
                  ),
                ),
              if (s.sosPanelOpen)
                TripOverlay(
                  child: SosPanel(
                    automatic: s.sosAutomatic,
                    driver: driver,
                    contacts: ref.watch(emergencyContactsProvider),
                    onClose: controller.closeSosPanel,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TripSheet extends ConsumerWidget {
  const _TripSheet({required this.state, required this.onLeave});

  final TripState state;

  final void Function({String? message}) onLeave;

  String get _status {
    final name = state.trip!.offer.driver.firstName;

    final rider = state.trip!.draft.rider?.firstName;

    return switch (state.phase) {
      TripPhase.enRoute => '$name llega en ${state.minutesLeft} min',

      TripPhase.waiting when state.boarded =>
        'Esperando que $name ingrese el PIN',

      TripPhase.waiting =>
        state.freeWaitLeft > Duration.zero
            ? '$name llegó'
            : rider == null
            ? '$name te está esperando'
            : '$name espera a $rider',

      _ when rider != null =>
        'En viaje · $rider llega en ${state.minutesLeft} min',

      _ => 'En viaje · llegas en ${state.minutesLeft} min',
    };
  }

  double get _progress => state.phase == TripPhase.waiting
      ? (state.waited.inSeconds / WaitRules.freeWait.inSeconds).clamp(0.0, 1.0)
      : state.progress;

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(tripProvider.notifier);

    final name = state.trip!.offer.driver.firstName;

    final arrived = state.phase == TripPhase.waiting;

    final reason = await showCancelReasonSheet(
      context,

      title: '¿Por qué cancelas el viaje?',

      reasons: tripCancelReasons,

      // RN-34: cancelling while the driver waits is a warning.
      warning: arrived
          ? '$name ya llegó y te está esperando. Si cancelas ahora recibes '
                'una advertencia, como si no te presentaras. No se te cobra '
                'nada, pero con 3 en 90 días tu cuenta se suspende.'
          : null,

      confirmLabel: arrived
          ? 'Cancelar y recibir advertencia'
          : 'Cancelar viaje',

      keepLabel: arrived ? 'No, sigo esperando' : 'No, seguir con el viaje',
    );

    if (reason == null || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    final refused = await controller.cancel(reason: reason);

    if (refused != null) {
      messenger.showSnackBar(SnackBar(content: Text(refused)));

      return;
    }

    if (!context.mounted) return;

    onLeave(
      message: arrived
          ? 'Viaje cancelado. ${warningMessage(ref.read(passengerStandingProvider))}'
          : 'Viaje cancelado',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;

    final trip = s.trip!;

    final driver = trip.offer.driver;

    final controller = ref.read(tripProvider.notifier);

    final text = Theme.of(context).textTheme;

    final service = ref.read(tripServiceProvider);

    return ListView(
      shrinkWrap: true,
      primary: false,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),

      children: [
        Text(_status, style: text.headlineSmall),

        const SizedBox(height: 10),

        ClipRRect(
          borderRadius: BorderRadius.circular(99),

          child: LinearProgressIndicator(
            value: _progress,

            minHeight: 6,

            color: AppColors.action,

            backgroundColor: AppColors.surfaceAlt,
          ),
        ),

        const SizedBox(height: 16),

        _DriverRow(driver: driver),

        if (s.phase != TripPhase.onTrip) ...[
          const SizedBox(height: 12),

          _PinBox(pin: trip.pin, rider: trip.draft.rider?.firstName),
        ],

        if (s.phase == TripPhase.waiting) ...[
          const SizedBox(height: 12),

          _WaitNotice(state: s),

          const SizedBox(height: 12),

          FilledButton(
            onPressed: s.boarded ? null : controller.boarded,

            child: Text(
              s.boarded
                  ? 'Esperando el PIN…'
                  : trip.draft.rider == null
                  ? 'Ya subí: ${driver.firstName} ingresa el PIN'
                  : '${trip.draft.rider!.firstName} ya subió: '
                        '${driver.firstName} ingresa el PIN',
            ),
          ),
        ],

        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => showTripChat(context, ref),

                icon: Badge(
                  isLabelVisible: s.unreadMessages > 0,

                  label: Text('${s.unreadMessages}'),

                  backgroundColor: AppColors.action,

                  child: const Icon(Icons.chat_bubble_outline),
                ),

                label: const Text('Chat'),
              ),
            ),

            const SizedBox(width: 10),

            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => trip.draft.rider == null
                    ? showShareTripSheet(
                        context,

                        ref,

                        tripShareMessage(trip, s.acceptedAt ?? DateTime.now()),
                      )
                    : shareOnWhatsApp(
                        context,

                        riderShareMessage(trip),

                        phone: trip.draft.rider!.phone,
                      ),

                icon: const Icon(Icons.share_outlined),

                label: Text(
                  trip.draft.rider == null
                      ? 'Compartir'
                      : 'Enviar a ${trip.draft.rider!.firstName}',

                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        _InfoRow('Tarifa acordada', formatSoles(trip.offer.price)),

        if (s.surcharge > 0)
          _InfoRow('Recargo por espera', formatSoles(s.surcharge)),

        _InfoRow(
          'Pago',

          '${trip.draft.payment.label}, directo a ${driver.firstName}',
        ),

        _InfoRow('Destino', trip.draft.destinationName),

        if (s.phase != TripPhase.onTrip) ...[
          const SizedBox(height: 8),

          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),

            onPressed: () => _confirmCancel(context, ref),

            child: const Text('Cancelar viaje'),
          ),
        ],

        if (demoMode &&
            s.phase == TripPhase.onTrip &&
            service is DemoTripControl)
          TextButton(
            onPressed: s.safetyCheckSecondsLeft == null
                ? (service as DemoTripControl).debugSimulateStop
                : null,

            child: const Text('Prueba: simular moto detenida 7 min'),
          ),
      ],
    );
  }
}

class _DriverRow extends StatelessWidget {
  const _DriverRow({required this.driver});

  final DriverSummary driver;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Row(
      children: [
        DriverAvatar(driver: driver, size: 52),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Wrap(
                spacing: 6,

                crossAxisAlignment: WrapCrossAlignment.center,

                children: [
                  Text(driver.firstName, style: text.titleMedium),

                  RankBadge(driver.rank),
                ],
              ),

              Text(
                '★ ${driver.rating} · ${driver.motorbike} '
                '${driver.color.toLowerCase()}',

                style: text.bodySmall,
              ),
            ],
          ),
        ),

        const SizedBox(width: 8),

        PlateBox(driver.plate),
      ],
    );
  }
}

class _PinBox extends StatelessWidget {
  const _PinBox({required this.pin, this.rider});

  final String pin;

  /// First name of whoever rides, when it is not the passenger.

  final String? rider;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),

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
                  rider == null
                      ? 'Díselo al conductor al subir'
                      : 'Envíaselo a $rider; lo dice al subir',

                  style: text.bodySmall,
                ),
              ],
            ),
          ),

          Text(pin, style: text.displaySmall?.copyWith(letterSpacing: 6)),
        ],
      ),
    );
  }
}

class _WaitNotice extends StatelessWidget {
  const _WaitNotice({required this.state});

  final TripState state;

  String _mmss(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final name = state.trip!.offer.driver.firstName;

    final rider = state.trip!.draft.rider?.firstName;

    final free = state.freeWaitLeft;

    final nearNoShow = state.waited < WaitRules.noShowAfter;

    final lines = [
      free > Duration.zero
          ? '$name ${rider == null ? 'te espera' : 'espera a $rider'}. '
                'Espera gratis: ${_mmss(free)}'
          : 'Pasaron los ${WaitRules.freeWait.inMinutes} minutos gratis. '
                'Se suma ${formatSoles(WaitRules.ratePerMinute)} por minuto.',

      if (state.surcharge > 0)
        'Recargo acumulado: ${formatSoles(state.surcharge)}',

      if (nearNoShow)
        'Si no sales en ${WaitRules.noShowAfter.inMinutes} minutos, $name '
            'puede irse y recibirías una advertencia.',
    ];

    return Container(
      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: AppColors.notice,

        borderRadius: BorderRadius.circular(12),

        border: Border.all(color: AppColors.noticeBorder),
      ),

      child: Text(
        lines.join('\n'),

        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;

  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),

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

/// The driver cancelled before the trip began: no cost, ask again.

class _DriverCancelledView extends StatelessWidget {
  const _DriverCancelledView({required this.state, required this.onDone});

  final TripState state;

  final void Function({String? message}) onDone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final name = state.trip!.offer.driver.firstName;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),

          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,

            crossAxisAlignment: CrossAxisAlignment.stretch,

            children: [
              const Icon(
                Icons.two_wheeler,

                size: 56,

                color: AppColors.textMuted,
              ),

              const SizedBox(height: 16),

              Text(
                '$name canceló el viaje',

                textAlign: TextAlign.center,

                style: text.headlineSmall,
              ),

              const SizedBox(height: 8),

              Text(
                state.messages.last.text,

                textAlign: TextAlign.center,

                style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
              ),

              const SizedBox(height: 4),

              Text(
                'No tiene ningún costo para ti.',

                textAlign: TextAlign.center,

                style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
              ),

              const SizedBox(height: 24),

              FilledButton(
                onPressed: () => onDone(),

                child: const Text('Pedir otra moto'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
