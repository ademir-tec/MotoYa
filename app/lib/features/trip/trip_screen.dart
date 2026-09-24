import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/demo.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/cancel_reason_sheet.dart';
import '../account/emergency_contacts.dart';
import '../fare/fare_rules.dart';
import '../passenger/huamanga_map.dart';
import '../passenger/passenger_home_controller.dart';
import '../ride/driver_summary.dart';
import '../ride/ride_search_controller.dart';
import 'safety_panels.dart';
import 'trip_chat_sheet.dart';
import 'trip_controller.dart';
import 'trip_end_views.dart';
import 'trip_links.dart';
import 'trip_service.dart';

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

    final frame = switch (s.phase) {
      TripPhase.enRoute => [s.approachStart ?? draft.pickup, draft.pickup],
      TripPhase.waiting => [draft.pickup],
      _ => [draft.pickup, draft.destination],
    };

    return PopScope(
      // The trip goes on if the passenger presses back; leaving happens
      // through cancel or the end of the trip.
      canPop: false,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final mapHeight = constraints.maxHeight * 0.40;
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: mapHeight + 24,
                  child: HuamangaMap(
                    pickup: draft.pickup,
                    destination: draft.destination,
                    route: draft.route,
                    mover: s.driverPosition,
                    frame: frame,
                  ),
                ),
                // Top left: the map credits live top right and must stay
                // visible (OpenFreeMap terms).
                Positioned(
                  top: 0,
                  left: 0,
                  child: SafeArea(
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
                Positioned(
                  top: mapHeight,
                  left: 0,
                  right: 0,
                  bottom: 0,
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
            );
          },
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
      // RN-34: the passenger sees the penalty before confirming.
      warning: arrived
          ? '$name ya llegó. Tendrás una penalidad de '
                '${formatSoles(WaitRules.cancelPenalty)} que le pagarás '
                'directo por Yape o Plin.'
          : null,
      confirmLabel: arrived
          ? 'Cancelar y pagar ${formatSoles(WaitRules.cancelPenalty)}'
          : 'Cancelar viaje',
      keepLabel: arrived ? 'No, sigo esperando' : 'No, seguir con el viaje',
    );
    if (reason == null || !context.mounted) return;
    final penalty = controller.cancel(reason: reason);
    onLeave(
      message: penalty > 0
          ? 'Viaje cancelado. Págale ${formatSoles(penalty)} a $name '
                'por Yape o Plin.'
          : 'Viaje cancelado sin penalidad',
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
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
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
                    ? shareOnWhatsApp(
                        context,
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
            child: Text(
              s.phase == TripPhase.enRoute
                  ? 'Cancelar viaje (sin penalidad)'
                  : 'Cancelar viaje',
            ),
          ),
        ],
        if (demoMode &&
            s.phase == TripPhase.onTrip &&
            service is FakeTripService)
          TextButton(
            onPressed: s.safetyCheckSecondsLeft == null
                ? service.debugSimulateStop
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
                  Text(driver.name, style: text.titleMedium),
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
    final nearNoShow =
        state.waited >= WaitRules.noShowAfter - const Duration(minutes: 2);
    final lines = [
      free > Duration.zero
          ? '$name ${rider == null ? 'te espera' : 'espera a $rider'}. '
                'Espera gratis: ${_mmss(free)}'
          : 'Pasaron los ${WaitRules.freeWait.inMinutes} minutos gratis. '
                'Se suma ${formatSoles(WaitRules.ratePerMinute)} por minuto.',
      if (state.surcharge > 0)
        'Recargo acumulado: ${formatSoles(state.surcharge)}',
      if (nearNoShow)
        'A los ${WaitRules.noShowAfter.inMinutes} minutos $name puede cancelar '
            'y se te aplicaría una penalidad de '
            '${formatSoles(WaitRules.cancelPenalty)}.',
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
