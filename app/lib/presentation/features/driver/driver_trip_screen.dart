import 'package:motoya/domain/demo_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/driver/driver_home_controller.dart';
import 'package:motoya/composition/features/driver/driver_trip_controller.dart';
import 'package:motoya/composition/features/driver/driver_trip_service.dart';
import 'package:motoya/composition/features/driver/wallet.dart';
import 'package:motoya/composition/runtime.dart';
import 'package:motoya/domain/features/driver/driver_trip_controller.dart';
import 'package:motoya/domain/features/driver/driver_trip_screen.dart';
import 'package:motoya/domain/features/driver/driver_trip_service.dart';
import 'package:motoya/domain/features/driver/route_guide.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/features/passenger/passenger_home_controller.dart';
import 'package:motoya/domain/features/places/routing_service.dart';
import 'package:motoya/domain/features/trip/trip_chat_sheet.dart';
import 'package:motoya/domain/features/trip/trip_service.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/driver/driver_trip_controller.dart';
import 'package:motoya/presentation/features/passenger/huamanga_map.dart';
import 'package:motoya/presentation/features/trip/trip_chat_sheet.dart';
import 'package:motoya/presentation/shared/widgets/cancel_reason_sheet.dart';
import 'package:motoya/presentation/shared/widgets/trip_done_header.dart';

/// The driver's trip with in-app navigation (RF-C12, RF-C13, RF-C17,

/// RF-C18, RF-C21).

class DriverTripScreen extends ConsumerWidget {
  const DriverTripScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(driverTripProvider);

    // What the server refused ("Todavía estás a 350 m…"), shown once.

    ref.listen(driverTripProvider.select((s) => s.notice), (_, notice) {
      if (notice == null) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(notice)));

      ref.read(driverTripProvider.notifier).clearNotice();
    });

    void backHome({String? message}) {
      final messenger = ScaffoldMessenger.of(context);

      ref.read(driverTripProvider.notifier).reset();

      ref.read(driverHomeProvider.notifier).dismissOutcome();

      context.go('/conductor');

      if (message != null) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    }

    return switch (s.phase) {
      DriverTripPhase.none => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: backHome,

            child: const Text('Volver al inicio'),
          ),
        ),
      ),

      DriverTripPhase.finished => _Finished(state: s, onDone: backHome),

      DriverTripPhase.noShow => _NoShow(state: s, onDone: backHome),

      DriverTripPhase.passengerCancelled => _PassengerCancelled(
        state: s,

        onDone: backHome,
      ),

      _ => _Live(state: s, onLeave: backHome),
    };
  }
}

class _Live extends ConsumerWidget {
  const _Live({required this.state, required this.onLeave});

  final DriverTripState state;

  final void Function({String? message}) onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;

    final r = s.request;

    final guide = ref.watch(driverGuideProvider);

    final position = s.position;

    final navigating = s.phase != DriverTripPhase.waiting;

    final next = navigating && guide != null && position != null
        ? guide.next(position)
        : null;

    return PopScope(
      // The ride goes on if the driver presses back.

      canPop: false,

      child: Scaffold(
        // While typing the PIN the sheet must stay above the keyboard; the

        // map shrinks meanwhile.
        resizeToAvoidBottomInset: s.phase == DriverTripPhase.waiting,

        body: LayoutBuilder(
          builder: (context, constraints) {
            final mapHeight = constraints.maxHeight * 0.5;

            return Stack(
              fit: StackFit.expand,

              children: [
                Positioned(
                  top: 0,

                  left: 0,

                  right: 0,

                  height: mapHeight + 24,

                  child: HuamangaMap(
                    pickup: r.pickup,

                    destination: r.destination,

                    // What is behind the driver disappears as they ride.
                    route: navigating && guide != null && position != null
                        ? guide.ahead(position)
                        : s.route?.points ?? const [],

                    mover: position,

                    moverOnBoard: s.phase == DriverTripPhase.onTrip,

                    follow: navigating ? position : null,

                    frame: [r.pickup],
                  ),
                ),

                if (next != null)
                  Positioned(
                    top: 0,

                    left: 0,

                    right: 0,

                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(12),

                        child: _NextTurn(
                          step: next.step,

                          meters: next.meters,

                          left: guide!.metersLeft(position!),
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
                        top: Radius.circular(20),
                      ),

                      boxShadow: [
                        BoxShadow(color: Color(0x14000000), blurRadius: 16),
                      ],
                    ),

                    child: SafeArea(
                      top: false,

                      child: _Sheet(state: s, onLeave: onLeave),
                    ),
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

/// The navigation banner: next maneuver, how far, and what is left.

class _NextTurn extends StatelessWidget {
  const _NextTurn({
    required this.step,

    required this.meters,

    required this.left,
  });

  final RouteStep step;

  final double meters;

  final double left;

  static IconData _icon(Maneuver m) => switch (m) {
    Maneuver.depart || Maneuver.straight => Icons.straight,

    Maneuver.slightLeft => Icons.turn_slight_left,

    Maneuver.left => Icons.turn_left,

    Maneuver.sharpLeft => Icons.turn_sharp_left,

    Maneuver.slightRight => Icons.turn_slight_right,

    Maneuver.right => Icons.turn_right,

    Maneuver.sharpRight => Icons.turn_sharp_right,

    Maneuver.uTurn => Icons.u_turn_left,

    Maneuver.roundabout => Icons.roundabout_right,

    Maneuver.arrive => Icons.flag,
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Semantics(
      liveRegion: true,

      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),

        decoration: BoxDecoration(
          color: AppColors.text,

          borderRadius: BorderRadius.circular(16),

          boxShadow: const [
            BoxShadow(color: Color(0x33000000), blurRadius: 10),
          ],
        ),

        child: Row(
          children: [
            Icon(_icon(step.maneuver), color: AppColors.surface, size: 40),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Text(
                    formatMeters(meters),

                    style: text.headlineSmall?.copyWith(
                      color: AppColors.surface,
                    ),
                  ),

                  Text(
                    step.text,

                    style: text.bodyLarge?.copyWith(color: AppColors.surface),

                    maxLines: 2,

                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            const SizedBox(width: 8),

            Text(
              'Faltan\n${formatMeters(left)}',

              textAlign: TextAlign.end,

              style: text.bodySmall?.copyWith(color: AppColors.border),
            ),
          ],
        ),
      ),
    );
  }
}

class _Sheet extends ConsumerWidget {
  const _Sheet({required this.state, required this.onLeave});

  final DriverTripState state;

  final void Function({String? message}) onLeave;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final reason = await showCancelReasonSheet(
      context,

      title: '¿Por qué cancelas el viaje?',

      reasons: driverCancelReasons,

      warning:
          'Cancelar un viaje que aceptaste cuenta para tu rango '
          '(máximo 5% de cancelaciones para Plata y Oro).',

      confirmLabel: 'Cancelar viaje',

      keepLabel: 'No, seguir con el viaje',
    );

    if (reason == null || !context.mounted) return;

    await ref.read(driverTripProvider.notifier).cancel(reason);

    onLeave(message: 'Viaje cancelado');
  }

  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(driverTripProvider.notifier);

    if (!state.nearDestination) {
      final ok = await showDialog<bool>(
        context: context,

        builder: (context) => AlertDialog(
          title: const Text('¿Terminar aquí?'),

          content: const Text(
            'Todavía no llegas al destino. El precio acordado no cambia.',
          ),

          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),

              child: const Text('Seguir'),
            ),

            TextButton(
              onPressed: () => Navigator.pop(context, true),

              child: const Text('Terminar'),
            ),
          ],
        ),
      );

      if (ok != true) return;
    }

    await controller.finish();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;

    final r = s.request;

    final text = Theme.of(context).textTheme;

    final controller = ref.read(driverTripProvider.notifier);

    final km = s.kmToTarget;

    final chat = OutlinedButton.icon(
      onPressed: () => showChatSheet(
        context,

        source: driverTripProvider.select(
          (d) => (
            messages: d.messages,

            open: d.isLive,

            peer: d.trip?.request.passengerName ?? 'el pasajero',
          ),
        ),

        me: ChatAuthor.driver,

        quickReplies: driverQuickReplies,

        onSend: controller.sendMessage,

        onRead: controller.markChatRead,
      ),

      icon: Badge(
        isLabelVisible: s.unreadMessages > 0,

        label: Text('${s.unreadMessages}'),

        backgroundColor: AppColors.action,

        child: const Icon(Icons.chat_bubble_outline),
      ),

      label: const Text('Chat'),
    );

    final children = switch (s.phase) {
      DriverTripPhase.toPickup => [
        Text('Recoge a ${r.passengerName}', style: text.headlineSmall),

        Text(
          '${r.pickupName}${km == null ? '' : ' · ${formatMeters(km * 1000)}'}',

          style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),

        const SizedBox(height: 14),

        FilledButton(
          onPressed: s.canArrive ? controller.arrived : null,

          child: Text(
            s.canArrive ? 'Llegué' : 'Llegué (se activa a 100 m del punto)',
          ),
        ),

        const SizedBox(height: 10),

        chat,

        _Row('Precio acordado', formatSoles(s.trip!.price)),

        _Row('Pago', r.payment.label),

        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),

          onPressed: () => _cancel(context, ref),

          child: const Text('Cancelar viaje'),
        ),
      ],

      DriverTripPhase.waiting => [
        Text('Esperando a ${r.passengerName}', style: text.headlineSmall),

        const SizedBox(height: 10),

        _WaitNotice(state: s),

        const SizedBox(height: 14),

        _PinEntry(state: s),

        const SizedBox(height: 10),

        chat,

        const SizedBox(height: 6),

        OutlinedButton(
          onPressed: s.noShowReady ? controller.noShow : null,

          child: Text(
            s.noShowReady
                ? 'Pasajero no se presentó'
                : s.waited < WaitRules.noShowAfter
                ? '"No se presentó" se activa a los '
                      '${WaitRules.noShowAfter.inMinutes} min'
                : 'Vuelve al punto (a ${WaitRules.noShowWithinMeters.round()} m) '
                      'para marcar "No se presentó"',

            textAlign: TextAlign.center,
          ),
        ),
      ],

      _ => [
        Text(
          'Llevando a ${r.passengerName} a ${r.destinationName}',

          style: text.headlineSmall,
        ),

        const SizedBox(height: 10),

        _Row(
          'Cobrar',

          '${formatSoles(s.trip!.price + s.surcharge)} · ${r.payment.label}',
        ),

        if (s.surcharge > 0)
          _Row('Incluye recargo por espera', formatSoles(s.surcharge)),

        const SizedBox(height: 14),

        FilledButton(
          onPressed: () => _finish(context, ref),

          child: const Text('Terminé el viaje'),
        ),

        const SizedBox(height: 10),

        chat,
      ],
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),

      children: [
        for (final w in children)
          Padding(padding: const EdgeInsets.only(bottom: 2), child: w),
      ],
    );
  }
}

class _WaitNotice extends StatelessWidget {
  const _WaitNotice({required this.state});

  final DriverTripState state;

  @override
  Widget build(BuildContext context) {
    final left = WaitRules.freeWait - state.waited;

    final mmss = left.isNegative
        ? null
        : '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: AppColors.notice,

        borderRadius: BorderRadius.circular(12),

        border: Border.all(color: AppColors.noticeBorder),
      ),

      child: Text(
        [
          mmss == null
              ? 'Terminó la espera gratis. Se suman '
                    '${formatSoles(WaitRules.ratePerMinute)} por minuto.'
              : 'Espera gratis: $mmss',

          if (state.surcharge > 0)
            'Recargo para el pasajero: ${formatSoles(state.surcharge)}',
        ].join('\n'),

        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}

/// RN-62: the passenger says the PIN; the driver types it to start.

class _PinEntry extends ConsumerStatefulWidget {
  const _PinEntry({required this.state});

  final DriverTripState state;

  @override
  ConsumerState<_PinEntry> createState() => _PinEntryState();
}

class _PinEntryState extends ConsumerState<_PinEntry> {
  final _pin = TextEditingController();

  bool _checking = false;

  @override
  void dispose() {
    _pin.dispose();

    super.dispose();
  }

  Future<void> _submit() async {
    if (_pin.text.length != 4 || _checking) return;

    setState(() => _checking = true);

    final result = await ref
        .read(driverTripProvider.notifier)
        .enterPin(_pin.text);

    if (!mounted) return;

    setState(() => _checking = false);

    if (result is! PinAccepted) _pin.clear();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;

    final text = Theme.of(context).textTheme;

    final service = ref.read(driverTripServiceProvider);

    if (s.pinLocked) {
      return Container(
        padding: const EdgeInsets.all(12),

        decoration: BoxDecoration(
          color: const Color(0xFFFDE2E2),

          borderRadius: BorderRadius.circular(12),
        ),

        child: Text(
          'Ingresaste un PIN incorrecto $maxPinTries veces. Avisamos a '
          'soporte; te llamarán para ayudarte.',

          style: text.bodyMedium,
        ),
      );
    }

    final wrongs = maxPinTries - s.pinTriesLeft;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,

      children: [
        TextField(
          controller: _pin,

          keyboardType: TextInputType.number,

          textAlign: TextAlign.center,

          maxLength: 4,

          inputFormatters: [FilteringTextInputFormatter.digitsOnly],

          style: text.headlineMedium?.copyWith(letterSpacing: 12),

          decoration: InputDecoration(
            labelText: 'PIN que te dice ${s.request.passengerName}',

            counterText: '',

            errorText: wrongs == 0
                ? null
                : 'PIN incorrecto ($wrongs de $maxPinTries intentos)',
          ),

          onChanged: (_) => setState(() {}),

          onSubmitted: (_) => _submit(),
        ),

        const SizedBox(height: 10),

        FilledButton(
          onPressed: _pin.text.length == 4 && !_checking ? _submit : null,

          child: const Text('Iniciar viaje'),
        ),

        if (demoMode && service is DemoDriverTripControl)
          Padding(
            padding: const EdgeInsets.only(top: 6),

            child: Text(
              'Prueba: el PIN del pasajero es ${(service as DemoDriverTripControl).debugPin}',

              textAlign: TextAlign.center,

              style: text.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _Finished extends ConsumerStatefulWidget {
  const _Finished({required this.state, required this.onDone});

  final DriverTripState state;

  final void Function({String? message}) onDone;

  @override
  ConsumerState<_Finished> createState() => _FinishedState();
}

class _FinishedState extends ConsumerState<_Finished> {
  int _stars = 0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final s = widget.state;

    final r = s.request;

    final c = s.closing!;

    final balance = ref.watch(driverAccountProvider).balance;

    final how = r.payment == PaymentMethod.cash
        ? 'En efectivo'
        : 'Por ${r.payment.label}';

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),

          children: [
            TripDoneHeader(
              title: '¡Viaje terminado!',

              subtitle: 'Llegaste a ${r.destinationName}',
            ),

            const SizedBox(height: 20),

            Container(
              padding: const EdgeInsets.all(16),

              decoration: BoxDecoration(
                color: const Color(0xFFE8F4F0),

                borderRadius: BorderRadius.circular(16),

                border: Border.all(color: AppColors.positive),
              ),

              child: Column(
                children: [
                  Text('Cobra a ${r.passengerName}', style: text.bodyLarge),

                  const SizedBox(height: 2),

                  Text(
                    formatSoles(c.total),

                    style: text.displaySmall?.copyWith(
                      color: AppColors.positive,

                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,

                      vertical: 4,
                    ),

                    decoration: BoxDecoration(
                      color: AppColors.surface,

                      borderRadius: BorderRadius.circular(999),
                    ),

                    child: Row(
                      mainAxisSize: MainAxisSize.min,

                      children: [
                        Icon(
                          r.payment == PaymentMethod.cash
                              ? Icons.payments_outlined
                              : Icons.qr_code_2,

                          size: 18,

                          color: AppColors.positive,
                        ),

                        const SizedBox(width: 6),

                        Text(how, style: text.labelLarge),
                      ],
                    ),
                  ),

                  if (c.surcharge > 0) ...[
                    const SizedBox(height: 8),

                    Text(
                      'Incluye ${formatSoles(c.surcharge)} de recargo por '
                      'espera',

                      style: text.bodySmall,
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),

              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,

                borderRadius: BorderRadius.circular(16),
              ),

              child: Column(
                children: [
                  _Row(
                    'Recorrido',

                    '${r.distanceKm.toStringAsFixed(1)} km · ~${r.minutes} min',
                  ),

                  _Row(
                    'Comisión MotoYa',

                    c.commission == 0
                        ? 'S/ 0.00 (lanzamiento)'
                        : '− ${formatSoles(c.commission)}',
                  ),

                  _Row(
                    'Ganas',

                    formatSoles(c.total - c.commission),

                    strong: true,
                  ),

                  if (c.commission > 0)
                    _Row('Saldo MotoYa', formatSoles(balance)),
                ],
              ),
            ),

            const SizedBox(height: 24),

            Text(
              '¿Cómo te fue con ${r.passengerName}?',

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

            FilledButton(
              onPressed: _stars == 0
                  ? null
                  : () {
                      ref
                          .read(driverTripProvider.notifier)
                          .ratePassenger(_stars);

                      widget.onDone(message: 'Listo. Sigues en línea.');
                    },

              child: const Text('Calificar y seguir'),
            ),

            TextButton(
              onPressed: () => widget.onDone(),

              child: const Text('Ahora no'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoShow extends StatelessWidget {
  const _NoShow({required this.state, required this.onDone});

  final DriverTripState state;

  final void Function({String? message}) onDone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final name = state.request.passengerName;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,

            children: [
              const Spacer(),

              Text(
                '$name no se presentó',

                style: text.headlineSmall,

                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 12),

              Text(
                'MotoYa le envía una advertencia; a la tercera vez que no se '
                'presenta, su cuenta se suspende. Ya puedes recibir otra '
                'solicitud.',

                style: text.bodyLarge,

                textAlign: TextAlign.center,
              ),

              const Spacer(),

              FilledButton(
                onPressed: () => onDone(),

                child: const Text('Volver a recibir solicitudes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.strong = false});

  final String label;

  final String value;

  /// What the driver takes home stands out in green.

  final bool strong;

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

              style: strong
                  ? text.titleMedium?.copyWith(color: AppColors.positive)
                  : text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// The passenger cancelled before boarding: the driver is free again.

class _PassengerCancelled extends StatelessWidget {
  const _PassengerCancelled({required this.state, required this.onDone});

  final DriverTripState state;

  final void Function({String? message}) onDone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,

            children: [
              const Spacer(),

              Text(
                state.messages.last.text,

                style: text.headlineSmall,

                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 12),

              Text(
                'No se te cobra comisión. Ya puedes recibir otra solicitud.',

                style: text.bodyLarge,

                textAlign: TextAlign.center,
              ),

              const Spacer(),

              FilledButton(
                onPressed: () => onDone(),

                child: const Text('Volver a recibir solicitudes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
